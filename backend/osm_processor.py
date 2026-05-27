import osmnx as ox
import numpy as np
from shapely.geometry import Polygon, MultiPolygon, Point
from shapely.ops import transform
from functools import lru_cache
import time
import logging

logger = logging.getLogger(__name__)

MAX_RADIUS = 1500
MAX_BUILDINGS = 2000
MAX_ROADS = 3000
COORDINATE_PRECISION = 2
DEFAULT_SIMPLIFY_TOLERANCE = 0.5

class OSMProcessor:
    _cache = {}
    _cache_ttl = 3600
    
    def __init__(self):
        try:
            ox.settings.use_cache = True
            ox.settings.log_console = False
            ox.settings.cache_folder = "./.osm_cache"
        except:
            pass
    
    @classmethod
    def _get_cache_key(cls, lat, lon, radius):
        return f"{lat:.4f}_{lon:.4f}_{radius}"
    
    @classmethod
    def _get_cached(cls, key):
        if key in cls._cache:
            timestamp, data = cls._cache[key]
            if time.time() - timestamp < cls._cache_ttl:
                return data
            else:
                del cls._cache[key]
        return None
    
    @classmethod
    def _set_cache(cls, key, data):
        cls._cache[key] = (time.time(), data)
        if len(cls._cache) > 50:
            oldest_key = min(cls._cache.keys(), key=lambda k: cls._cache[k][0])
            del cls._cache[oldest_key]
    
    def get_city_data(self, lat, lon, radius=500, timeout=30):
        start_time = time.time()
        
        if radius > MAX_RADIUS:
            radius = MAX_RADIUS
            logger.warning(f"Radius limited to {MAX_RADIUS}m")
        
        cache_key = self._get_cache_key(lat, lon, radius)
        cached = self._get_cached(cache_key)
        if cached:
            logger.info(f"Cache hit for {cache_key}")
            return cached
        
        point = (lat, lon)
        
        try:
            G = ox.graph_from_point(point, dist=radius, network_type='drive', simplify=True, truncate_by_edge=True)
            if time.time() - start_time > timeout:
                raise TimeoutError("Road graph download timed out")
            roads_data = self._process_roads(G, lat, lon, start_time, timeout)
        except Exception as e:
            logger.warning(f"Failed to get roads: {e}")
            roads_data = []
        
        if time.time() - start_time > timeout:
            raise TimeoutError(f"Processing timed out after {timeout}s")
        
        try:
            tags = {'building': True}
            buildings = ox.features_from_point(point, tags=tags, dist=radius)
            if time.time() - start_time > timeout:
                raise TimeoutError("Building download timed out")
            buildings_data = self._process_buildings(buildings, lat, lon, start_time, timeout)
        except Exception as e:
            logger.warning(f"Failed to get buildings: {e}")
            buildings_data = []
        
        bounds = self._calculate_bounds_fast(roads_data, buildings_data)
        
        result = {
            'center': {'lat': lat, 'lon': lon},
            'radius': radius,
            'bounds': bounds,
            'roads': roads_data,
            'buildings': buildings_data,
            'stats': {
                'road_count': len(roads_data),
                'building_count': len(buildings_data),
                'process_time': round(time.time() - start_time, 2)
            }
        }
        
        self._set_cache(cache_key, result)
        
        return result
    
    def _process_roads(self, G, center_lat, center_lon, start_time, timeout):
        if G is None or len(G.edges()) == 0:
            return []
        
        roads = []
        cos_lat = np.cos(np.radians(center_lat))
        scale = 111000
        
        try:
            nodes, edges = ox.graph_to_gdfs(G, nodes=True, edges=True)
        except Exception as e:
            logger.warning(f"Failed to convert graph: {e}")
            return []
        
        edges = edges.head(MAX_ROADS)
        
        for _, edge in edges.iterrows():
            if time.time() - start_time > timeout:
                break
            
            try:
                geometry = edge.get('geometry', None)
                if geometry is None:
                    u, v = edge.name[:2]
                    if u not in nodes.index or v not in nodes.index:
                        continue
                    u_node = nodes.loc[u]
                    v_node = nodes.loc[v]
                    coords = [(u_node.x, u_node.y), (v_node.x, v_node.y)]
                else:
                    try:
                        simplified = geometry.simplify(DEFAULT_SIMPLIFY_TOLERANCE, preserve_topology=True)
                        coords = list(simplified.coords)
                    except:
                        coords = list(geometry.coords)
                
                if len(coords) < 2:
                    continue
                
                lons = np.array([c[0] for c in coords])
                lats = np.array([c[1] for c in coords])
                
                xs = (lons - center_lon) * scale * cos_lat
                ys = (lats - center_lat) * scale
                
                local_coords = [
                    {'x': round(x, COORDINATE_PRECISION), 'y': round(y, COORDINATE_PRECISION)}
                    for x, y in zip(xs, ys)
                ]
                
                highway_val = edge.get('highway', 'unknown')
                if isinstance(highway_val, list):
                    highway_val = highway_val[0] if highway_val else 'unknown'
                
                name = edge.get('name', '')
                if isinstance(name, list):
                    name = name[0] if name else ''
                
                lanes_val = edge.get('lanes', 1)
                if isinstance(lanes_val, list):
                    lanes_val = lanes_val[0] if lanes_val else 1
                try:
                    lanes = int(lanes_val) if lanes_val else 1
                except:
                    lanes = 1
                
                width_val = edge.get('width', 5)
                if isinstance(width_val, list):
                    width_val = width_val[0] if width_val else 5
                try:
                    width = float(width_val) if width_val else 5
                except:
                    width = 5
                
                road = {
                    'id': f"road_{len(roads)}",
                    'c': local_coords,
                    't': str(highway_val)[:15],
                    'n': str(name)[:30],
                    'l': lanes,
                    'w': width
                }
                roads.append(road)
            except Exception as e:
                continue
        
        return roads
    
    def _process_buildings(self, buildings, center_lat, center_lon, start_time, timeout):
        if buildings is None or buildings.empty:
            return []
        
        buildings_list = []
        cos_lat = np.cos(np.radians(center_lat))
        scale = 111000
        
        buildings = buildings.head(MAX_BUILDINGS)
        
        for _, building in buildings.iterrows():
            if time.time() - start_time > timeout:
                break
            
            try:
                geometry = building.geometry
                if geometry is None or geometry.is_empty:
                    continue
                
                coords = self._extract_polygon_coords(geometry)
                if not coords or len(coords) < 3:
                    continue
                
                if len(coords) > 20:
                    try:
                        simplified = geometry.simplify(1.0, preserve_topology=True)
                        coords = self._extract_polygon_coords(simplified)
                        if not coords or len(coords) < 3:
                            continue
                    except:
                        pass
                
                lons = np.array([c[0] for c in coords])
                lats = np.array([c[1] for c in coords])
                
                xs = (lons - center_lon) * scale * cos_lat
                ys = (lats - center_lat) * scale
                
                local_coords = [
                    {'x': round(x, COORDINATE_PRECISION), 'y': round(y, COORDINATE_PRECISION)}
                    for x, y in zip(xs, ys)
                ]
                
                btype = building.get('building', 'unknown')
                if isinstance(btype, list):
                    btype = btype[0] if btype else 'unknown'
                
                name = building.get('name', '')
                if isinstance(name, list):
                    name = name[0] if name else ''
                
                levels_val = building.get('building:levels', 1)
                if isinstance(levels_val, list):
                    levels_val = levels_val[0] if levels_val else 1
                try:
                    levels = int(levels_val) if levels_val else 1
                except:
                    levels = 1
                
                try:
                    area = float(geometry.area) if hasattr(geometry, 'area') else 0
                except:
                    area = 0
                
                building_data = {
                    'id': f"b_{len(buildings_list)}",
                    'c': local_coords,
                    't': str(btype)[:15],
                    'n': str(name)[:30],
                    'l': levels,
                    'a': round(area, 2)
                }
                buildings_list.append(building_data)
            except Exception as e:
                continue
        
        return buildings_list
    
    def _extract_polygon_coords(self, geometry):
        coords = []
        
        try:
            if isinstance(geometry, Polygon):
                coords = list(geometry.exterior.coords)
            elif isinstance(geometry, MultiPolygon):
                if len(geometry.geoms) > 0:
                    coords = list(geometry.geoms[0].exterior.coords)
            else:
                coords = list(geometry.exterior.coords)
        except:
            coords = []
        
        return coords
    
    def _calculate_bounds_fast(self, roads, buildings):
        min_x, max_x = float('inf'), float('-inf')
        min_y, max_y = float('inf'), float('-inf')
        
        for road in roads:
            for c in road.get('c', []):
                x, y = c.get('x', 0), c.get('y', 0)
                min_x = min(min_x, x)
                max_x = max(max_x, x)
                min_y = min(min_y, y)
                max_y = max(max_y, y)
        
        for building in buildings:
            for c in building.get('c', []):
                x, y = c.get('x', 0), c.get('y', 0)
                min_x = min(min_x, x)
                max_x = max(max_x, x)
                min_y = min(min_y, y)
                max_y = max(max_y, y)
        
        return {
            'min_x': round(min_x, 1) if min_x != float('inf') else -100,
            'max_x': round(max_x, 1) if max_x != float('-inf') else 100,
            'min_y': round(min_y, 1) if min_y != float('inf') else -100,
            'max_y': round(max_y, 1) if max_y != float('-inf') else 100
        }

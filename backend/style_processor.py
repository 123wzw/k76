import random
import math
from typing import Dict, List, Any

STYLE_CONFIGS = {
    "modern": {
        "id": "modern",
        "name": "Modern",
        "description": "Contemporary urban architecture",
        "road_color": [0.55, 0.55, 0.6],
        "sidewalk_color": [0.7, 0.7, 0.72],
        "background_color": [0.15, 0.16, 0.18],
        "building_defaults": {
            "height_range": [8, 40],
            "color_palette": [
                [0.55, 0.6, 0.7],
                [0.6, 0.55, 0.5],
                [0.5, 0.55, 0.6],
                [0.65, 0.6, 0.55],
                [0.5, 0.5, 0.55]
            ],
            "window_density": 0.7,
            "roof_style": "flat",
            "base_color_variation": 0.1
        },
        "building_type_overrides": {
            "residential": {"height_range": [6, 25], "color_palette": [[0.45, 0.55, 0.7]]},
            "commercial": {"height_range": [15, 60], "color_palette": [[0.85, 0.7, 0.4]]},
            "industrial": {"height_range": [5, 15], "color_palette": [[0.45, 0.45, 0.45]]},
            "office": {"height_range": [20, 80], "color_palette": [[0.75, 0.75, 0.8]]}
        }
    },
    "cyberpunk": {
        "id": "cyberpunk",
        "name": "Cyberpunk",
        "description": "Neon-lit futuristic cityscape",
        "road_color": [0.2, 0.2, 0.3],
        "sidewalk_color": [0.3, 0.25, 0.4],
        "background_color": [0.05, 0.02, 0.1],
        "building_defaults": {
            "height_range": [15, 120],
            "color_palette": [
                [0.2, 0.1, 0.3],
                [0.15, 0.15, 0.35],
                [0.25, 0.1, 0.4],
                [0.1, 0.2, 0.35],
                [0.3, 0.05, 0.25]
            ],
            "neon_colors": [
                [1.0, 0.0, 0.8],
                [0.0, 1.0, 0.9],
                [1.0, 0.3, 0.0],
                [0.5, 0.0, 1.0],
                [0.0, 1.0, 0.5]
            ],
            "window_density": 0.9,
            "roof_style": "antenna",
            "neon_density": 0.6,
            "hologram_chance": 0.3
        },
        "building_type_overrides": {
            "residential": {"height_range": [10, 50], "neon_density": 0.4},
            "commercial": {"height_range": [25, 100], "neon_density": 0.8, "hologram_chance": 0.5},
            "industrial": {"height_range": [8, 25], "neon_density": 0.2},
            "office": {"height_range": [30, 150], "neon_density": 0.9, "hologram_chance": 0.6}
        }
    },
    "medieval": {
        "id": "medieval",
        "name": "Medieval",
        "description": "Historical European town",
        "road_color": [0.4, 0.32, 0.22],
        "sidewalk_color": [0.5, 0.42, 0.3],
        "background_color": [0.18, 0.15, 0.1],
        "building_defaults": {
            "height_range": [4, 12],
            "color_palette": [
                [0.55, 0.35, 0.2],
                [0.6, 0.45, 0.3],
                [0.5, 0.3, 0.15],
                [0.65, 0.4, 0.25],
                [0.45, 0.3, 0.2]
            ],
            "roof_colors": [
                [0.5, 0.2, 0.1],
                [0.4, 0.25, 0.1],
                [0.35, 0.15, 0.05]
            ],
            "roof_style": "pitched",
            "window_density": 0.4,
            "tower_chance": 0.15,
            "wall_chance": 0.3
        },
        "building_type_overrides": {
            "residential": {"height_range": [3, 8], "color_palette": [[0.5, 0.35, 0.2]]},
            "church": {"height_range": [10, 20], "roof_style": "dome", "tower_chance": 0.8},
            "commercial": {"height_range": [4, 10], "color_palette": [[0.6, 0.4, 0.2]]},
            "castle": {"height_range": [8, 18], "tower_chance": 1.0, "wall_chance": 1.0}
        }
    },
    "steampunk": {
        "id": "steampunk",
        "name": "Steampunk",
        "description": "Victorian industrial era",
        "road_color": [0.4, 0.35, 0.3],
        "sidewalk_color": [0.5, 0.45, 0.35],
        "background_color": [0.12, 0.08, 0.05],
        "building_defaults": {
            "height_range": [6, 25],
            "color_palette": [
                [0.45, 0.3, 0.15],
                [0.5, 0.35, 0.2],
                [0.4, 0.28, 0.15],
                [0.55, 0.38, 0.22]
            ],
            "metal_colors": [
                [0.6, 0.5, 0.4],
                [0.5, 0.45, 0.35]
            ],
            "roof_style": "dome_industrial",
            "window_density": 0.5,
            "pipe_density": 0.6,
            "smoke_chance": 0.4,
            "gear_chance": 0.3
        },
        "building_type_overrides": {
            "industrial": {"height_range": [10, 30], "pipe_density": 0.9, "smoke_chance": 0.8},
            "commercial": {"height_range": [6, 15], "gear_chance": 0.5},
            "residential": {"height_range": [5, 12], "pipe_density": 0.3}
        }
    },
    "ancient": {
        "id": "ancient",
        "name": "Ancient",
        "description": "Classical antiquity",
        "road_color": [0.5, 0.45, 0.35],
        "sidewalk_color": [0.6, 0.55, 0.45],
        "background_color": [0.2, 0.15, 0.08],
        "building_defaults": {
            "height_range": [5, 15],
            "color_palette": [
                [0.7, 0.65, 0.5],
                [0.75, 0.7, 0.55],
                [0.65, 0.6, 0.45]
            ],
            "roof_style": "columned",
            "window_density": 0.3,
            "column_chance": 0.6,
            "marble_variation": 0.15
        },
        "building_type_overrides": {
            "temple": {"height_range": [8, 18], "column_chance": 1.0, "roof_style": "pediment"},
            "residential": {"height_range": [3, 8], "column_chance": 0.2}
        }
    },
    "sci_fi": {
        "id": "sci_fi",
        "name": "Sci-Fi",
        "description": "Futuristic space colony",
        "road_color": [0.3, 0.35, 0.4],
        "sidewalk_color": [0.4, 0.45, 0.5],
        "background_color": [0.02, 0.05, 0.08],
        "building_defaults": {
            "height_range": [10, 80],
            "color_palette": [
                [0.3, 0.5, 0.6],
                [0.25, 0.45, 0.55],
                [0.35, 0.55, 0.65]
            ],
            "accent_colors": [
                [0.0, 0.8, 1.0],
                [0.5, 1.0, 0.8],
                [0.8, 0.9, 1.0]
            ],
            "window_density": 0.95,
            "roof_style": "dome_smooth",
            "solar_panel_chance": 0.5,
            "antenna_chance": 0.4
        },
        "building_type_overrides": {
            "office": {"height_range": [20, 100], "solar_panel_chance": 0.8},
            "residential": {"height_range": [8, 40], "antenna_chance": 0.2}
        }
    }
}

ROAD_STYLE_PRESETS = {
    "modern": {"width": 1.0, "glow": 0.0, "texture": "asphalt"},
    "cyberpunk": {"width": 1.2, "glow": 0.3, "texture": "neon_asphalt"},
    "medieval": {"width": 0.8, "glow": 0.0, "texture": "cobblestone"},
    "steampunk": {"width": 0.9, "glow": 0.0, "texture": "brick"},
    "ancient": {"width": 0.85, "glow": 0.0, "texture": "stone"},
    "sci_fi": {"width": 1.1, "glow": 0.2, "texture": "plasma_road"}
}


class StyleProcessor:
    def __init__(self):
        self._rng = random.Random()
    
    def get_available_styles(self) -> List[Dict[str, str]]:
        return [
            {"id": style_id, "name": config["name"], "description": config["description"]}
            for style_id, config in STYLE_CONFIGS.items()
        ]
    
    def get_style_config(self, style_id: str) -> Dict[str, Any]:
        return STYLE_CONFIGS.get(style_id, STYLE_CONFIGS["modern"])
    
    def apply_style_to_city(self, city_data: Dict, style_id: str, seed: int = None) -> Dict:
        if seed is not None:
            self._rng.seed(seed)
        
        config = self.get_style_config(style_id)
        defaults = config["building_defaults"]
        overrides = config.get("building_type_overrides", {})
        
        buildings = city_data.get("buildings", [])
        
        for building in buildings:
            btype = building.get("t", building.get("building_type", "unknown"))
            type_config = overrides.get(btype, {})
            
            merged = {**defaults, **type_config}
            style_data = self._generate_building_style(building, merged, config)
            building["style"] = style_data
        
        city_data["style_info"] = {
            "id": config["id"],
            "name": config["name"],
            "road_color": config["road_color"],
            "sidewalk_color": config["sidewalk_color"],
            "background_color": config["background_color"],
            "road_preset": ROAD_STYLE_PRESETS.get(style_id, ROAD_STYLE_PRESETS["modern"])
        }
        
        return city_data
    
    def _generate_building_style(self, building: Dict, config: Dict, style_config: Dict) -> Dict:
        style = {}
        
        height_range = config.get("height_range", [5, 20])
        base_height = self._rng.uniform(height_range[0], height_range[1])
        
        levels = building.get("l", building.get("levels", 1))
        if levels and levels > 1:
            base_height = max(base_height, levels * 3.0)
        
        style["height"] = round(base_height, 1)
        style["floors"] = max(1, int(base_height / 3.5))
        
        palette = config.get("color_palette", [[0.5, 0.5, 0.5]])
        base_color = self._rng.choice(palette)
        
        variation = config.get("base_color_variation", 0.1)
        color = [
            max(0, min(1, base_color[0] + self._rng.uniform(-variation, variation))),
            max(0, min(1, base_color[1] + self._rng.uniform(-variation, variation))),
            max(0, min(1, base_color[2] + self._rng.uniform(-variation, variation)))
        ]
        style["base_color"] = [round(c, 3) for c in color]
        
        style["roof_style"] = config.get("roof_style", "flat")
        
        window_density = config.get("window_density", 0.5)
        style["has_windows"] = self._rng.random() < window_density
        
        if style["has_windows"]:
            window_color = self._get_window_color(style_config)
            style["window_color"] = window_color
            style["window_lit"] = self._rng.random() < 0.6
        
        neon_colors = config.get("neon_colors")
        if neon_colors:
            neon_density = config.get("neon_density", 0.5)
            if self._rng.random() < neon_density:
                style["neon_color"] = self._rng.choice(neon_colors)
                style["neon_intensity"] = self._rng.uniform(0.5, 1.0)
        
        accent_colors = config.get("accent_colors")
        if accent_colors:
            style["accent_color"] = self._rng.choice(accent_colors)
        
        roof_colors = config.get("roof_colors")
        if roof_colors:
            style["roof_color"] = self._rng.choice(roof_colors)
        
        metal_colors = config.get("metal_colors")
        if metal_colors:
            style["metal_color"] = self._rng.choice(metal_colors)
        
        for chance_prop in ["hologram_chance", "tower_chance", "wall_chance", 
                           "solar_panel_chance", "antenna_chance", "gear_chance",
                           "smoke_chance", "column_chance"]:
            chance = config.get(chance_prop)
            if chance:
                prop_name = chance_prop.replace("_chance", "")
                style["has_" + prop_name] = self._rng.random() < chance
        
        pipe_density = config.get("pipe_density")
        if pipe_density:
            style["pipe_density"] = round(self._rng.uniform(0, pipe_density), 2)
        
        return style
    
    def _get_window_color(self, style_config: Dict) -> List[float]:
        style_id = style_config.get("id", "modern")
        
        window_colors = {
            "modern": [0.8, 0.85, 0.9],
            "cyberpunk": [0.9, 0.95, 1.0],
            "medieval": [0.3, 0.25, 0.15],
            "steampunk": [0.6, 0.5, 0.3],
            "ancient": [0.2, 0.15, 0.1],
            "sci_fi": [0.7, 0.9, 1.0]
        }
        
        base = window_colors.get(style_id, window_colors["modern"])
        return [round(c + self._rng.uniform(-0.05, 0.05), 3) for c in base]

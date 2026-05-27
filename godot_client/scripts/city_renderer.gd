extends Node2D

signal render_progress(progress: float)
signal render_complete()
signal render_cancelled()

var city_data: Dictionary = {}
var roads: Array = []
var buildings: Array = []

var _road_layer: Node2D
var _building_layer: Node2D
var _effect_layer: Node2D
var _background: ColorRect

var _is_rendering: bool = false
var _cancel_render: bool = false
var _current_zoom: float = 1.0
var _buildings_per_frame: int = 30
var _current_style: String = "modern"
var _style_info: Dictionary = {}

var _building_templates: Dictionary = {
	"modern": {
		"base_alpha": 0.85,
		"show_roof": false,
		"show_outline": true,
		"outline_width": 1.0,
		"outline_color": Color(0.3, 0.3, 0.35, 0.6)
	},
	"cyberpunk": {
		"base_alpha": 0.9,
		"show_roof": false,
		"show_outline": true,
		"outline_width": 1.5,
		"outline_color": Color(1.0, 0.0, 0.8, 0.5),
		"glow_intensity": 0.3,
		"neon_border_chance": 0.4
	},
	"medieval": {
		"base_alpha": 0.9,
		"show_roof": true,
		"roof_alpha": 0.95,
		"show_outline": true,
		"outline_width": 2.0,
		"outline_color": Color(0.3, 0.2, 0.1, 0.8)
	},
	"steampunk": {
		"base_alpha": 0.88,
		"show_roof": true,
		"roof_alpha": 0.9,
		"show_outline": true,
		"outline_width": 1.5,
		"outline_color": Color(0.4, 0.25, 0.1, 0.7)
	},
	"ancient": {
		"base_alpha": 0.85,
		"show_roof": false,
		"show_outline": true,
		"outline_width": 2.0,
		"outline_color": Color(0.5, 0.4, 0.2, 0.7)
	},
	"sci_fi": {
		"base_alpha": 0.85,
		"show_roof": false,
		"show_outline": true,
		"outline_width": 1.2,
		"outline_color": Color(0.0, 0.8, 1.0, 0.6),
		"glow_intensity": 0.15
	}
}

func _ready():
	_background = ColorRect.new()
	_background.color = Color(0.15, 0.16, 0.18, 1.0)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	
	_road_layer = Node2D.new()
	_road_layer.name = "RoadLayer"
	add_child(_road_layer)
	
	_building_layer = Node2D.new()
	_building_layer.name = "BuildingLayer"
	add_child(_building_layer)
	
	_effect_layer = Node2D.new()
	_effect_layer.name = "EffectLayer"
	add_child(_effect_layer)

func set_city_data(data: Dictionary) -> void:
	city_data = data
	roads = data.get("roads", [])
	buildings = data.get("buildings", [])
	_style_info = data.get("style_info", {})
	_current_style = _style_info.get("id", "modern")
	
	_apply_background_color()
	
	print("City data: ", roads.size(), " roads, ", buildings.size(), " buildings, style: ", _current_style)

func clear_city() -> void:
	cancel_render()
	
	city_data.clear()
	roads.clear()
	buildings.clear()
	_style_info.clear()
	_current_style = "modern"
	
	_clear_layer(_road_layer)
	_clear_layer(_building_layer)
	_clear_layer(_effect_layer)
	
	_background.color = Color(0.15, 0.16, 0.18, 1.0)
	
	queue_redraw()

func cancel_render() -> void:
	if _is_rendering:
		_cancel_render = true
		_is_rendering = false
		emit_signal("render_cancelled")

func _clear_layer(layer: Node2D) -> void:
	for child in layer.get_children():
		if is_instance_valid(child):
			child.queue_free()

func _apply_background_color() -> void:
	var bg = _style_info.get("background_color", [0.15, 0.16, 0.18])
	_background.color = Color(bg[0], bg[1], bg[2], 1.0)

func get_bounds() -> Dictionary:
	return city_data.get("bounds", {})

func get_center() -> Dictionary:
	return city_data.get("center", {})

func render_city(zoom_level: float = 1.0) -> void:
	cancel_render()
	_current_zoom = zoom_level
	_is_rendering = true
	_cancel_render = false
	
	_clear_layer(_road_layer)
	_clear_layer(_building_layer)
	_clear_layer(_effect_layer)
	
	_render_roads_styled()
	
	if buildings.size() > 0:
		_render_buildings_incremental.call_deferred()
	else:
		_is_rendering = false
		emit_signal("render_complete")

func _render_roads_styled() -> void:
	if roads.is_empty():
		return
	
	var road_color = _style_info.get("road_color", [0.55, 0.55, 0.6])
	var road_preset = _style_info.get("road_preset", {})
	var road_width = road_preset.get("width", 1.0)
	
	var road_lines = Line2D.new()
	road_lines.width = 3.0 * _current_zoom * road_width
	road_lines.default_color = Color(road_color[0], road_color[1], road_color[2])
	road_lines.joint_mode = Line2D.LINE_JOINT_ROUND
	road_lines.cap_mode = Line2D.LINE_CAP_ROUND
	
	if _current_style == "cyberpunk":
		road_lines.begin_cap_mode = Line2D.LINE_CAP_ROUND
		road_lines.end_cap_mode = Line2D.LINE_CAP_ROUND
	
	var all_points: PackedVector2Array = PackedVector2Array()
	
	for road in roads:
		if _cancel_render:
			break
		
		var coordinates = road.get("c", road.get("coordinates", []))
		if coordinates.size() < 2:
			continue
		
		for i in range(coordinates.size()):
			var coord = coordinates[i]
			var x = coord.get("x", 0.0) * _current_zoom
			var y = -coord.get("y", 0.0) * _current_zoom
			all_points.append(Vector2(x, y))
		
		if all_points.size() > 0 and i < coordinates.size() - 1:
			all_points.append(Vector2.INF)
	
	road_lines.points = all_points
	_road_layer.add_child(road_lines)
	
	if _current_style == "medieval":
		_render_cobblestone_effect()

func _render_cobblestone_effect() -> void:
	var texture_rect = ColorRect.new()
	texture_rect.color = Color(0.45, 0.38, 0.25, 0.15)
	var bounds = get_bounds()
	var width = (bounds.get("max_x", 500) - bounds.get("min_x", -500)) * _current_zoom
	var height = (bounds.get("max_y", 500) - bounds.get("min_y", -500)) * _current_zoom
	texture_rect.position = Vector2(bounds.get("min_x", -500) * _current_zoom, -bounds.get("max_y", 500) * _current_zoom)
	texture_rect.size = Vector2(width, height)
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effect_layer.add_child(texture_rect)

func _render_buildings_incremental() -> void:
	var total = buildings.size()
	var processed = 0
	var template = _building_templates.get(_current_style, _building_templates["modern"])
	
	for i in range(total):
		if _cancel_render:
			_is_rendering = false
			return
		
		var building = buildings[i]
		_process_styled_building(building, template)
		processed += 1
		
		if processed % _buildings_per_frame == 0:
			var progress = float(processed) / float(total)
			emit_signal("render_progress", progress)
			await get_tree().process_frame
	
	_is_rendering = false
	emit_signal("render_progress", 1.0)
	emit_signal("render_complete")

func _process_styled_building(building: Dictionary, template: Dictionary) -> void:
	var coordinates = building.get("c", building.get("coordinates", []))
	if coordinates.size() < 3:
		return
	
	var style = building.get("style", {})
	if style.is_empty():
		style = _generate_fallback_style(building)
	
	var points: PackedVector2Array = PackedVector2Array()
	points.resize(coordinates.size())
	
	for i in range(coordinates.size()):
		var coord = coordinates[i]
		var x = coord.get("x", 0.0) * _current_zoom
		var y = -coord.get("y", 0.0) * _current_zoom
		points[i] = Vector2(x, y)
	
	var base_color = style.get("base_color", [0.5, 0.5, 0.5])
	var color = Color(base_color[0], base_color[1], base_color[2], template.get("base_alpha", 0.85))
	
	var building_node = Node2D.new()
	
	var polygon = Polygon2D.new()
	polygon.polygon = points
	polygon.color = color
	polygon.antialiased = false
	building_node.add_child(polygon)
	
	if template.get("show_outline", true):
		var outline = Line2D.new()
		var outline_points: PackedVector2Array = PackedVector2Array()
		outline_points.resize(points.size() + 1)
		for j in range(points.size()):
			outline_points[j] = points[j]
		outline_points[points.size()] = points[0]
		outline.points = outline_points
		outline.width = template.get("outline_width", 1.0) * _current_zoom
		outline.default_color = template.get("outline_color", Color(0.3, 0.3, 0.3, 0.6))
		building_node.add_child(outline)
	
	if template.get("show_roof", false):
		var roof_color = style.get("roof_color", [0.5, 0.3, 0.2])
		var roof_alpha = template.get("roof_alpha", 0.9)
		var roof = Polygon2D.new()
		var roof_points = _get_roof_polygon(points, 0.3)
		roof.polygon = roof_points
		roof.color = Color(roof_color[0], roof_color[1], roof_color[2], roof_alpha)
		building_node.add_child(roof)
	
	if style.get("has_windows", false) and _current_style != "medieval":
		var window_color = style.get("window_color", [0.8, 0.85, 0.9])
		var window_lit = style.get("window_lit", false)
		_render_windows(building_node, points, window_color, window_lit)
	
	if style.get("neon_color"):
		_render_neon_outline(building_node, points, style.get("neon_color"), style.get("neon_intensity", 0.5))
	
	if style.get("has_hologram", false):
		_render_hologram(building_node, points)
	
	if style.get("has_antenna", false):
		_render_antenna(building_node, points)
	
	if style.get("has_solar_panel", false):
		_render_solar_panel(building_node, points)
	
	if style.get("has_tower", false):
		_render_tower(building_node, points)
	
	if style.get("has_smoke", false):
		_render_smoke(building_node, points)
	
	if style.get("has_column", false):
		_render_columns(building_node, points)
	
	var height = style.get("height", 10.0)
	building_node.z_index = int(height / 5.0)
	
	var name = building.get("n", building.get("name", ""))
	if name != "":
		building_node.tooltip_text = name
	
	_building_layer.add_child(building_node)

func _generate_fallback_style(building: Dictionary) -> Dictionary:
	var btype = building.get("t", building.get("building_type", "unknown"))
	var style = {}
	
	match _current_style:
		"modern":
			style.base_color = [0.55, 0.6, 0.7]
		"cyberpunk":
			style.base_color = [0.2, 0.1, 0.3]
			style.neon_color = [1.0, 0.0, 0.8]
			style.neon_intensity = 0.4
		"medieval":
			style.base_color = [0.55, 0.35, 0.2]
			style.roof_color = [0.5, 0.2, 0.1]
		"steampunk":
			style.base_color = [0.45, 0.3, 0.15]
			style.roof_color = [0.5, 0.4, 0.2]
		"ancient":
			style.base_color = [0.7, 0.65, 0.5]
		"sci_fi":
			style.base_color = [0.3, 0.5, 0.6]
			style.accent_color = [0.0, 0.8, 1.0]
		_:
			style.base_color = [0.5, 0.5, 0.55]
	
	style.height = 10.0
	style.has_windows = true
	
	return style

func _get_roof_polygon(base_points: PackedVector2Array, scale: float) -> PackedVector2Array:
	var center = Vector2.ZERO
	for p in base_points:
		center += p
	center /= float(base_points.size())
	
	var roof_points: PackedVector2Array = PackedVector2Array()
	roof_points.resize(base_points.size())
	
	for i in range(base_points.size()):
		var p = base_points[i]
		roof_points[i] = center + (p - center) * scale
	
	return roof_points

func _render_windows(parent: Node2D, points: PackedVector2Array, window_color: Array, lit: bool) -> void:
	var window_rect = ColorRect.new()
	var bounds = _get_points_bounds(points)
	
	var win_color = Color(window_color[0], window_color[1], window_color[2], 0.4)
	if lit:
		win_color.a = 0.6
	
	window_rect.color = win_color
	window_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var win_size = Vector2(
		min(bounds.size.x * 0.6, 3.0 * _current_zoom),
		min(bounds.size.y * 0.6, 3.0 * _current_zoom)
	)
	
	window_rect.position = bounds.position + (bounds.size - win_size) * 0.5
	window_rect.size = win_size
	parent.add_child(window_rect)

func _render_neon_outline(parent: Node2D, points: PackedVector2Array, neon_color: Array, intensity: float) -> void:
	var neon = Line2D.new()
	var neon_points: PackedVector2Array = PackedVector2Array()
	neon_points.resize(points.size() + 1)
	for j in range(points.size()):
		neon_points[j] = points[j]
	neon_points[points.size()] = points[0]
	neon.points = neon_points
	neon.width = 2.0 * _current_zoom
	neon.default_color = Color(neon_color[0], neon_color[1], neon_color[2], intensity)
	parent.add_child(neon)

func _render_hologram(parent: Node2D, points: PackedVector2Array) -> void:
	var center = Vector2.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	
	var holo = ColorRect.new()
	holo.color = Color(0.0, 1.0, 0.8, 0.2)
	holo.size = Vector2(8.0 * _current_zoom, 15.0 * _current_zoom)
	holo.position = center - holo.size * 0.5
	holo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holo)

func _render_antenna(parent: Node2D, points: PackedVector2Array) -> void:
	var center = Vector2.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	
	var antenna = Line2D.new()
	antenna.points = PackedVector2Array([
		center,
		center + Vector2(0, -12.0 * _current_zoom)
	])
	antenna.width = 1.5 * _current_zoom
	antenna.default_color = Color(0.8, 0.8, 0.9, 0.7)
	parent.add_child(antenna)

func _render_solar_panel(parent: Node2D, points: PackedVector2Array) -> void:
	var bounds = _get_points_bounds(points)
	var panel = ColorRect.new()
	panel.color = Color(0.1, 0.15, 0.3, 0.8)
	panel.size = Vector2(min(bounds.size.x * 0.7, 10.0 * _current_zoom), min(bounds.size.y * 0.5, 6.0 * _current_zoom))
	panel.position = bounds.position + (bounds.size - panel.size) * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)

func _render_tower(parent: Node2D, points: PackedVector2Array) -> void:
	var center = Vector2.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	
	var tower = Polygon2D.new()
	var tower_size = Vector2(4.0 * _current_zoom, 8.0 * _current_zoom)
	tower.polygon = PackedVector2Array([
		center + Vector2(-tower_size.x, -tower_size.y),
		center + Vector2(tower_size.x, -tower_size.y),
		center + Vector2(tower_size.x * 0.5, -tower_size.y * 1.5),
		center + Vector2(-tower_size.x * 0.5, -tower_size.y * 1.5)
	])
	tower.color = Color(0.6, 0.5, 0.3, 0.9)
	parent.add_child(tower)

func _render_smoke(parent: Node2D, points: PackedVector2Array) -> void:
	var center = Vector2.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	
	var smoke = ColorRect.new()
	smoke.color = Color(0.5, 0.5, 0.5, 0.3)
	smoke.size = Vector2(10.0 * _current_zoom, 10.0 * _current_zoom)
	smoke.position = center + Vector2(-5.0 * _current_zoom, -15.0 * _current_zoom)
	smoke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(smoke)

func _render_columns(parent: Node2D, points: PackedVector2Array) -> void:
	var bounds = _get_points_bounds(points)
	var column_count = max(2, int(bounds.size.x / (6.0 * _current_zoom)))
	var column_width = 1.5 * _current_zoom
	var spacing = bounds.size.x / float(column_count)
	
	for i in range(column_count):
		var col = ColorRect.new()
		col.color = Color(0.6, 0.55, 0.4, 0.9)
		col.size = Vector2(column_width, bounds.size.y)
		col.position = Vector2(bounds.position.x + spacing * float(i) + (spacing - column_width) * 0.5, bounds.position.y)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(col)

func _get_points_bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	
	var min_p = points[0]
	var max_p = points[0]
	
	for p in points:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	
	return Rect2(min_p, max_p - min_p)

func _get_building_color(building_type: String) -> Color:
	match building_type:
		"residential", "house", "detached", "terrace", "semidetached_house":
			return Color(0.4, 0.55, 0.7, 0.85)
		"commercial", "retail", "shop", "store":
			return Color(0.9, 0.65, 0.3, 0.85)
		"industrial", "warehouse", "factory":
			return Color(0.5, 0.5, 0.5, 0.85)
		"apartments", "flats":
			return Color(0.3, 0.5, 0.85, 0.85)
		"office", "commercial;office", "office;commercial":
			return Color(0.85, 0.5, 0.5, 0.85)
		"school", "university", "college":
			return Color(0.5, 0.7, 0.5, 0.85)
		"hospital", "clinic", "healthcare":
			return Color(0.95, 0.8, 0.8, 0.85)
		"church", "mosque", "synagogue", "temple":
			return Color(0.7, 0.6, 0.8, 0.85)
		"garage", "carport", "parking":
			return Color(0.6, 0.6, 0.5, 0.85)
		"roof", "canopy", "covered":
			return Color(0.5, 0.5, 0.6, 0.5)
		"yes", "building":
			return Color(0.55, 0.55, 0.65, 0.8)
		_:
			return Color(0.5, 0.5, 0.55, 0.8)

func is_rendering() -> bool:
	return _is_rendering

func set_buildings_per_frame(count: int) -> void:
	_buildings_per_frame = max(5, count)

func update_zoom(new_zoom: float) -> void:
	if abs(new_zoom - _current_zoom) > 0.01 and not _is_rendering:
		_current_zoom = new_zoom
		render_city(new_zoom)

func _draw() -> void:
	pass

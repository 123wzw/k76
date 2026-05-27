extends Node2D

@onready var lat_input: LineEdit = $ControlPanel/VBoxContainer/LatInput
@onready var lon_input: LineEdit = $ControlPanel/VBoxContainer/LonInput
@onready var radius_input: LineEdit = $ControlPanel/VBoxContainer/RadiusInput
@onready var style_option: OptionButton = $ControlPanel/VBoxContainer/StyleContainer/StyleOption
@onready var seed_input: LineEdit = $ControlPanel/VBoxContainer/SeedContainer/SeedInput
@onready var generate_button: Button = $ControlPanel/VBoxContainer/ButtonContainer/GenerateButton
@onready var cancel_button: Button = $ControlPanel/VBoxContainer/ButtonContainer/CancelButton
@onready var clear_button: Button = $ControlPanel/VBoxContainer/ButtonContainer/ClearButton
@onready var zoom_slider: HSlider = $ControlPanel/VBoxContainer/ZoomContainer/ZoomSlider
@onready var status_label: Label = $ControlPanel/VBoxContainer/StatusContainer/StatusLabel
@onready var info_label: Label = $ControlPanel/VBoxContainer/InfoContainer/InfoLabel
@onready var progress_bar: ProgressBar = $ControlPanel/VBoxContainer/ProgressContainer/ProgressBar
@onready var progress_label: Label = $ControlPanel/VBoxContainer/ProgressContainer/ProgressLabel
@onready var city_renderer: Node2D = $CityRenderer
@onready var api_client: Node2D = $APIClient
@onready var camera: Camera2D = $Camera2D

var current_zoom: float = 1.0
var is_dragging: bool = false
var last_mouse_position: Vector2 = Vector2.ZERO
var is_busy: bool = false
var current_stage: String = ""
var available_styles: Array = [
	{"id": "modern", "name": "Modern"},
	{"id": "cyberpunk", "name": "Cyberpunk"},
	{"id": "medieval", "name": "Medieval"},
	{"id": "steampunk", "name": "Steampunk"},
	{"id": "ancient", "name": "Ancient"},
	{"id": "sci_fi", "name": "Sci-Fi"}
]

const MAX_RADIUS = 1500
const MIN_RADIUS = 100
const SUGGESTED_RADIUS = 500

func _ready():
	lat_input.text = "39.9042"
	lon_input.text = "116.4074"
	radius_input.text = "500"
	radius_input.placeholder_text = "%d-%d (suggested %d)" % [MIN_RADIUS, MAX_RADIUS, SUGGESTED_RADIUS]
	
	_populate_style_options()
	seed_input.text = ""
	seed_input.placeholder_text = "Random seed (optional)"
	
	generate_button.pressed.connect(_on_generate_pressed)
	cancel_button.pressed.connect(_on_cancel_pressed)
	clear_button.pressed.connect(_on_clear_pressed)
	zoom_slider.value_changed.connect(_on_zoom_changed)
	
	api_client.city_data_received.connect(_on_city_data_received)
	api_client.city_data_failed.connect(_on_city_data_failed)
	api_client.request_completed.connect(_on_request_completed)
	api_client.request_progress.connect(_on_request_progress)
	api_client.request_cancelled.connect(_on_request_cancelled)
	
	city_renderer.render_progress.connect(_on_render_progress)
	city_renderer.render_complete.connect(_on_render_complete)
	city_renderer.render_cancelled.connect(_on_render_cancelled)
	
	cancel_button.visible = false
	progress_bar.visible = false
	progress_label.visible = false
	status_label.text = "Ready"
	
	zoom_slider.min_value = 0.3
	zoom_slider.max_value = 5.0
	zoom_slider.value = 1.0
	zoom_slider.step = 0.1

func _populate_style_options() -> void:
	style_option.clear()
	for style in available_styles:
		style_option.add_item(style.name, style_option.item_count)

func _get_selected_style() -> String:
	var index = style_option.selected
	if index >= 0 and index < available_styles.size():
		return available_styles[index].id
	return "modern"

func _on_generate_pressed() -> void:
	if is_busy:
		return
	
	var lat_str = lat_input.text.strip_edges()
	var lon_str = lon_input.text.strip_edges()
	var radius_str = radius_input.text.strip_edges()
	var seed_str = seed_input.text.strip_edges()
	
	if lat_str == "" or lon_str == "":
		_show_error("Please enter both latitude and longitude")
		return
	
	var lat: float = 0.0
	var lon: float = 0.0
	var radius: int = SUGGESTED_RADIUS
	var seed: int = -1
	
	if not lat_str.is_valid_float():
		_show_error("Invalid latitude format")
		return
	if not lon_str.is_valid_float():
		_show_error("Invalid longitude format")
		return
	
	lat = lat_str.to_float()
	lon = lon_str.to_float()
	
	if radius_str != "" and radius_str.is_valid_int():
		radius = radius_str.to_int()
		if radius < MIN_RADIUS:
			radius = MIN_RADIUS
			radius_input.text = str(radius)
		if radius > MAX_RADIUS:
			radius = MAX_RADIUS
			radius_input.text = str(radius)
	
	if lat < -90.0 or lat > 90.0:
		_show_error("Latitude must be between -90 and 90")
		return
	if lon < -180.0 or lon > 180.0:
		_show_error("Longitude must be between -180 and 180")
		return
	
	if seed_str != "" and seed_str.is_valid_int():
		seed = seed_str.to_int()
	
	if radius > 800:
		_show_warning("Large radius may be slow or timeout. Consider using 500-800m for dense areas.")
	
	var style = _get_selected_style()
	_start_operation("download")
	status_label.text = "Downloading city data [%s]..." % style
	info_label.text = "Requesting %dm radius at %.4f, %.4f" % [radius, lat, lon]
	api_client.request_city_data(lat, lon, radius, style, seed)

func _on_cancel_pressed() -> void:
	if api_client.is_requesting:
		api_client.cancel_request()
	elif city_renderer.is_rendering():
		city_renderer.cancel_render()

func _on_clear_pressed() -> void:
	if city_renderer.is_rendering():
		city_renderer.cancel_render()
	
	city_renderer.clear_city()
	status_label.text = "Cleared"
	info_label.text = "No data loaded"
	camera.position = Vector2.ZERO
	camera.zoom = Vector2.ONE
	zoom_slider.value = 1.0
	current_zoom = 1.0
	_hide_progress()

func _on_zoom_changed(value: float) -> void:
	current_zoom = value
	camera.zoom = Vector2(current_zoom, current_zoom)
	
	if not city_renderer.roads.is_empty() and not city_renderer.is_rendering():
		city_renderer.update_zoom(current_zoom)

func _on_city_data_received(data: Dictionary) -> void:
	_start_operation("render")
	status_label.text = "Generating city..."
	
	city_renderer.set_city_data(data)
	
	var bounds = data.get("bounds", {})
	var roads_count = data.get("roads", []).size()
	var buildings_count = data.get("buildings", []).size()
	var stats = data.get("stats", {})
	var proc_time = stats.get("process_time", 0)
	var style_info = data.get("style_info", {})
	var style_name = style_info.get("name", "Unknown")
	
	info_label.text = "Downloaded [%s]: %d roads, %d buildings (%.1fs)" % [style_name, roads_count, buildings_count, proc_time]
	
	if buildings_count > 500:
		city_renderer.set_buildings_per_frame(15)
	elif buildings_count > 200:
		city_renderer.set_buildings_per_frame(25)
	else:
		city_renderer.set_buildings_per_frame(40)
	
	city_renderer.render_city(current_zoom)
	
	_fit_camera_to_bounds(bounds)

func _on_city_data_failed(error: String) -> void:
	_end_operation()
	_show_error(error)

func _on_request_completed() -> void:
	pass

func _on_request_progress(progress: float) -> void:
	if current_stage == "download":
		_update_progress(progress, "Downloading")

func _on_request_cancelled() -> void:
	_end_operation()
	status_label.text = "Request cancelled"
	_hide_progress()

func _on_render_progress(progress: float) -> void:
	if current_stage == "render":
		_update_progress(progress, "Rendering")

func _on_render_complete() -> void:
	_end_operation()
	
	var data = city_renderer.city_data
	if data:
		var style_info = data.get("style_info", {})
		var style_name = style_info.get("name", "Unknown")
		var roads_count = data.get("roads", []).size()
		var buildings_count = data.get("buildings", []).size()
		
		info_label.text = "%s: %d roads, %d buildings" % [style_name, roads_count, buildings_count]
	
	status_label.text = "Complete"
	_hide_progress()

func _on_render_cancelled() -> void:
	_end_operation()
	status_label.text = "Render cancelled"
	_hide_progress()

func _start_operation(stage: String) -> void:
	is_busy = true
	current_stage = stage
	generate_button.disabled = true
	clear_button.disabled = true
	cancel_button.visible = true
	progress_bar.visible = true
	progress_label.visible = true
	progress_bar.value = 0.0

func _end_operation() -> void:
	is_busy = false
	current_stage = ""
	generate_button.disabled = false
	clear_button.disabled = false
	cancel_button.visible = false
	_hide_progress()

func _update_progress(progress: float, label: String) -> void:
	progress_bar.value = progress * 100.0
	progress_label.text = "%s: %d%%" % [label, int(progress * 100.0)]

func _hide_progress() -> void:
	progress_bar.visible = false
	progress_label.visible = false

func _show_error(message: String) -> void:
	status_label.text = "Error"
	status_label.modulate = Color(1, 0.4, 0.4)
	info_label.text = message
	info_label.modulate = Color(1, 0.6, 0.6)
	
	var t = create_tween()
	t.tween_property(status_label, "modulate", Color(1, 1, 1), 3.0)
	t.tween_property(info_label, "modulate", Color(1, 1, 1), 3.0)

func _show_warning(message: String) -> void:
	status_label.text = "Warning"
	status_label.modulate = Color(1, 0.8, 0.4)
	info_label.text = message
	info_label.modulate = Color(1, 0.9, 0.6)

func _fit_camera_to_bounds(bounds: Dictionary) -> void:
	var min_x = bounds.get("min_x", -100)
	var max_x = bounds.get("max_x", 100)
	var min_y = bounds.get("min_y", -100)
	var max_y = bounds.get("max_y", 100)
	
	var center_x = (min_x + max_x) / 2.0
	var center_y = -(min_y + max_y) / 2.0
	
	camera.position = Vector2(center_x, center_y)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed:
			is_dragging = true
			last_mouse_position = event.position
		else:
			is_dragging = false
	elif event is InputEventMouseMotion and is_dragging:
		var delta = event.position - last_mouse_position
		camera.position -= delta / current_zoom
		last_mouse_position = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		var new_zoom = clamp(current_zoom + 0.1, 0.3, 5.0)
		zoom_slider.value = new_zoom
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		var new_zoom = clamp(current_zoom - 0.1, 0.3, 5.0)
		zoom_slider.value = new_zoom

extends Node2D

signal city_data_received(data)
signal city_data_failed(error)
signal request_progress(progress)
signal request_completed()
signal request_cancelled()

var http_request: HTTPRequest
var base_url: String = "http://localhost:8000"
var is_requesting: bool = false
var request_timeout: float = 50.0
var request_timer: float = 0.0
var pending_request: int = 0

var current_style: String = "modern"
var current_seed: int = -1

func _ready():
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)

func _process(delta: float) -> void:
	if is_requesting:
		request_timer += delta
		var progress = clamp(request_timer / request_timeout, 0.0, 1.0)
		emit_signal("request_progress", progress)
		
		if request_timer >= request_timeout:
			cancel_request()
			emit_signal("city_data_failed", "Request timed out after %ds. Try reducing radius." % int(request_timeout))

func request_city_data(lat: float, lon: float, radius: int = 500, style: String = "modern", seed: int = -1) -> void:
	if is_requesting:
		cancel_request()
		await get_tree().process_frame
	
	is_requesting = true
	request_timer = 0.0
	current_style = style
	current_seed = seed
	
	var url = "%s/api/city?lat=%s&lon=%s&radius=%d&style=%s" % [
		base_url, str(lat), str(lon), radius, style
	]
	if seed >= 0:
		url += "&seed=" + str(seed)
	
	var error = http_request.request(url)
	if error != OK:
		is_requesting = false
		emit_signal("city_data_failed", "Failed to send request: " + error_string(error))
	else:
		pending_request = http_request.get_http_client_status()

func post_city_data(lat: float, lon: float, radius: int = 500, style: String = "modern", seed: int = -1) -> void:
	if is_requesting:
		cancel_request()
		await get_tree().process_frame
	
	is_requesting = true
	request_timer = 0.0
	current_style = style
	current_seed = seed
	
	var url = "%s/api/generate-city" % base_url
	var headers = ["Content-Type: application/json"]
	
	var request_body = {
		"lat": lat,
		"lon": lon,
		"radius": radius,
		"style": style
	}
	if seed >= 0:
		request_body["seed"] = seed
	
	var body_str = JSON.stringify(request_body)
	
	var error = http_request.request(url, headers, HTTPClient.METHOD_POST, body_str)
	if error != OK:
		is_requesting = false
		emit_signal("city_data_failed", "Failed to send request: " + error_string(error))

func cancel_request() -> void:
	if is_requesting and http_request:
		http_request.cancel_request()
		is_requesting = false
		request_timer = 0.0
		emit_signal("request_cancelled")
		emit_signal("request_completed")

func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	is_requesting = false
	request_timer = 0.0
	
	if result == HTTPRequest.RESULT_CANCELED:
		emit_signal("city_data_failed", "Request cancelled")
		emit_signal("request_completed")
		return
	
	if result != HTTPRequest.RESULT_SUCCESS:
		emit_signal("city_data_failed", "Network error: " + get_result_string(result))
		emit_signal("request_completed")
		return
	
	match response_code:
		200:
			_handle_success_response(body)
		408:
			emit_signal("city_data_failed", "Server timeout. The area is too large or dense. Try smaller radius.")
		400:
			emit_signal("city_data_failed", "Invalid request parameters")
		500:
			emit_signal("city_data_failed", "Server error. Try again later.")
		_:
			emit_signal("city_data_failed", "Server returned code: %d" % response_code)
	
	emit_signal("request_completed")

func _handle_success_response(body: PackedByteArray) -> void:
	var json = JSON.new()
	var parse_result = json.parse(body.get_string_from_utf8())
	
	if parse_result != OK:
		emit_signal("city_data_failed", "Failed to parse server response")
		return
	
	var response_data = json.data
	
	if not is_instance_valid(response_data):
		emit_signal("city_data_failed", "Invalid response format")
		return
	
	if response_data.get("success", false):
		var city_data = response_data.get("data")
		var from_cache = response_data.get("from_cache", false)
		var proc_time = response_data.get("processing_time", 0)
		
		if from_cache:
			print("Loaded from cache in ", proc_time, "s")
		else:
			print("Generated in ", proc_time, "s")
		
		emit_signal("city_data_received", city_data)
	else:
		var error_msg = response_data.get("error", "Unknown error")
		emit_signal("city_data_failed", "Server error: " + error_msg)

func get_result_string(result: int) -> String:
	match result:
		HTTPRequest.RESULT_SUCCESS:
			return "Success"
		HTTPRequest.RESULT_CANCELED:
			return "Cancelled"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "Response too large"
		HTTPRequest.RESULT_TRANSFER_SIZE_LIMIT_EXCEEDED:
			return "Transfer limit exceeded"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Connection failed - check if server is running"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS handshake error"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response from server"
		HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED:
			return "Decompression failed"
		HTTPRequest.RESULT_REQUEST_FAILED:
			return "Request failed"
		_:
			return "Unknown error: " + str(result)

func set_base_url(url: String) -> void:
	base_url = url

func error_string(error: int) -> String:
	match error:
		OK:
			return "OK"
		ERR_UNCONFIGURED:
			return "ERR_UNCONFIGURED"
		ERR_BUSY:
			return "ERR_BUSY"
		ERR_INVALID_PARAMETER:
			return "ERR_INVALID_PARAMETER"
		_:
			return "Unknown error: " + str(error)

func set_timeout(timeout_seconds: float) -> void:
	request_timeout = timeout_seconds

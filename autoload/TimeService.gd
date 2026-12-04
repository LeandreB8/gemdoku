# res://autoload/TimeService.gd
extends Node

const RESET_HOUR: int = 10
const MONTHS: Dictionary = {
	"Jan": 1, "Feb": 2, "Mar": 3, "Apr": 4, "May": 5, "Jun": 6,
	"Jul": 7, "Aug": 8, "Sep": 9, "Oct": 10, "Nov": 11, "Dec": 12
}

var network_offset: float = 0.0
var has_network_time: bool = false
var http_request: HTTPRequest
var sync_timer: float = 0.0
var _cached_period_id: String = ""

signal period_changed(new_period: String)

func _ready() -> void:
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.timeout = 3.0
	http_request.request_completed.connect(_on_head_completed)
	_cached_period_id = get_current_period_id()
	sync_network_time()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		sync_network_time()
		_check_period_transition()

func _process(delta: float) -> void:
	sync_timer += delta
	var interval = 15.0 if not has_network_time else 180.0
	if sync_timer >= interval:
		sync_timer = 0.0
		sync_network_time()
	_check_period_transition()

func _check_period_transition() -> void:
	var cur_p = get_current_period_id()
	if not _cached_period_id.is_empty() and cur_p != _cached_period_id:
		_cached_period_id = cur_p
		period_changed.emit(cur_p)

func sync_network_time() -> void:
	if not http_request:
		return
	if http_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	http_request.request("https://cloudflare.com", ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_HEAD)

func _parse_http_date(date_str: String) -> int:
	var clean = date_str.strip_edges()
	if "," in clean:
		var comma_idx = clean.find(",")
		clean = clean.substr(comma_idx + 1).strip_edges()
	var parts = clean.split(" ", false)
	if parts.size() >= 4:
		var day = parts[0].to_int()
		var month_str = parts[1]
		var month = MONTHS.get(month_str, 0)
		var year = parts[2].to_int()
		var time_parts = parts[3].split(":")
		if time_parts.size() >= 3 and month > 0 and year > 0 and day > 0:
			var hour = time_parts[0].to_int()
			var minute = time_parts[1].to_int()
			var second = time_parts[2].to_int()
			var dt = {
				"year": year,
				"month": month,
				"day": day,
				"hour": hour,
				"minute": minute,
				"second": second
			}
			return Time.get_unix_time_from_datetime_dict(dt)
	return 0

func _on_head_completed(_result: int, _response_code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	for h in headers:
		if h.to_lower().begins_with("date:"):
			var date_str = h.substr(5).strip_edges()
			var remote_ts = _parse_http_date(date_str)
			if remote_ts > 0:
				network_offset = float(remote_ts) - Time.get_unix_time_from_system()
				has_network_time = true
				LeaderboardManager.sync_all_async()
				break

func get_trusted_unix_time() -> float:
	var now = Time.get_unix_time_from_system()
	if abs(network_offset) > 120.0:
		now += network_offset
	return now

func get_trusted_datetime() -> Dictionary:
	var tz = Time.get_time_zone_from_system()
	var tz_offset_sec = int(tz.get("bias", 0)) * 60
	var local_ts = int(get_trusted_unix_time()) + tz_offset_sec
	return Time.get_datetime_dict_from_unix_time(local_ts)

func get_current_period_id() -> String:
	var dt = get_trusted_datetime()
	var year = dt["year"]
	var month = dt["month"]
	var day = dt["day"]
	var hour = dt["hour"]
	
	if hour < RESET_HOUR:
		# Période de la veille (24h plus tôt)
		var tz = Time.get_time_zone_from_system()
		var tz_offset_sec = int(tz.get("bias", 0)) * 60
		var prev_ts = int(get_trusted_unix_time()) - 86400 + tz_offset_sec
		var prev_dt = Time.get_datetime_dict_from_unix_time(prev_ts)
		return "%04d-%02d-%02d-10h" % [prev_dt["year"], prev_dt["month"], prev_dt["day"]]
	return "%04d-%02d-%02d-10h" % [year, month, day]

func get_previous_period_id() -> String:
	var dt = get_trusted_datetime()
	var tz = Time.get_time_zone_from_system()
	var tz_offset_sec = int(tz.get("bias", 0)) * 60
	var cur_ts = int(get_trusted_unix_time())
	var sub_sec = 86400 if dt["hour"] >= RESET_HOUR else 172800
	var prev_ts = cur_ts - sub_sec + tz_offset_sec
	var prev_dt = Time.get_datetime_dict_from_unix_time(prev_ts)
	return "%04d-%02d-%02d-10h" % [prev_dt["year"], prev_dt["month"], prev_dt["day"]]

func get_time_until_next_reset() -> Dictionary:
	var dt = get_trusted_datetime()
	var tz = Time.get_time_zone_from_system()
	var tz_offset_sec = int(tz.get("bias", 0)) * 60
	var cur_ts = int(get_trusted_unix_time())
	var cur_local_ts = cur_ts + tz_offset_sec
	
	var next_dt = dt.duplicate()
	next_dt["minute"] = 0
	next_dt["second"] = 0
	
	if dt["hour"] < RESET_HOUR:
		next_dt["hour"] = RESET_HOUR
	else:
		var tomorrow_ts = cur_local_ts + 86400
		var t_dict = Time.get_datetime_dict_from_unix_time(tomorrow_ts)
		next_dt["year"] = t_dict["year"]
		next_dt["month"] = t_dict["month"]
		next_dt["day"] = t_dict["day"]
		next_dt["hour"] = RESET_HOUR

	var next_local_ts = Time.get_unix_time_from_datetime_dict(next_dt)
	var delta = max(0, next_local_ts - cur_local_ts)
	var hrs = int(delta / 3600)
	var rem = delta % 3600
	var mins = int(rem / 60)
	var secs = rem % 60
	var formatted = "%02dh %02dm %02ds" % [hrs, mins, secs]
	return {"hours": hrs, "minutes": mins, "seconds": secs, "formatted": formatted}

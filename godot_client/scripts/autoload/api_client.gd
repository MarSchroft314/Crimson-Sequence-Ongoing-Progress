extends Node

var base_url: String = "http://127.0.0.1:8000"
var access_token: String = ""


func _ready() -> void:
	var env_url := OS.get_environment("API_BASE_URL")
	if not env_url.is_empty():
		base_url = env_url.rstrip("/")


func request_json(
	method: HTTPClient.Method,
	path: String,
	body: Variant = null,
	extra_headers: PackedStringArray = PackedStringArray(),
	timeout_sec: float = 15.0
) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = timeout_sec
	add_child(http)

	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Accept: application/json",
	])
	if not access_token.is_empty():
		headers.append("Authorization: Bearer " + access_token)
	for h in extra_headers:
		headers.append(h)

	var payload_str := ""
	if body != null:
		payload_str = JSON.stringify(body)

	var err := http.request(base_url + path, headers, method, payload_str)
	if err != OK:
		http.queue_free()
		return {
			"ok": false,
			"status": 0,
			"data": null,
			"error_code": "HTTP_REQUEST_ERROR",
			"error_message": "Failed to connect to Crimson Sequence server (%s)." % base_url,
			"error_details": {},
		}

	var result: Array = await http.request_completed
	http.queue_free()

	var req_result: int = int(result[0])
	var status: int = int(result[1])
	var raw_body: PackedByteArray = result[3]
	var text := raw_body.get_string_from_utf8()

	if req_result != HTTPRequest.RESULT_SUCCESS and status == 0:
		return {
			"ok": false,
			"status": 0,
			"data": null,
			"error_code": "NETWORK_UNREACHABLE",
			"error_message": "Backend unreachable at %s. Ensure FastAPI server is running." % base_url,
			"error_details": {},
		}

	var parsed: Variant = null
	if not text.is_empty():
		var json := JSON.new()
		if json.parse(text) == OK:
			parsed = json.data

	if status >= 200 and status < 300:
		return {
			"ok": true,
			"status": status,
			"data": parsed,
			"error_code": "",
			"error_message": "",
			"error_details": {},
		}

	var err_code := "HTTP_%d" % status
	var err_msg := "Request failed (%d)." % status
	var err_details: Dictionary = {}
	if parsed is Dictionary and parsed.has("detail"):
		var detail: Variant = parsed["detail"]
		if detail is Dictionary:
			err_code = str(detail.get("code", err_code))
			err_msg = str(detail.get("message", err_msg))
			var det: Variant = detail.get("details", {})
			if det is Dictionary:
				err_details = det
		elif detail is String:
			err_msg = detail

	return {
		"ok": false,
		"status": status,
		"data": parsed,
		"error_code": err_code,
		"error_message": err_msg,
		"error_details": err_details,
	}


func demo_login() -> Dictionary:
	var res := await request_json(HTTPClient.METHOD_POST, "/api/auth/demo", {})
	if res["ok"] and res["data"] is Dictionary:
		access_token = str(res["data"].get("access_token", ""))
	return res


func demo_reset() -> Dictionary:
	var res := await request_json(HTTPClient.METHOD_POST, "/api/auth/demo/reset", {})
	if res["ok"] and res["data"] is Dictionary:
		access_token = str(res["data"].get("access_token", ""))
	return res


func login(username: String, password: String) -> Dictionary:
	var res := await request_json(
		HTTPClient.METHOD_POST,
		"/api/auth/login",
		{"username": username, "password": password}
	)
	if res["ok"] and res["data"] is Dictionary:
		access_token = str(res["data"].get("access_token", ""))
	return res


func register_character(payload: Dictionary) -> Dictionary:
	var res := await request_json(HTTPClient.METHOD_POST, "/api/auth/register", payload)
	if res["ok"] and res["data"] is Dictionary:
		access_token = str(res["data"].get("access_token", ""))
	return res


func fetch_me() -> Dictionary:
	return await request_json(HTTPClient.METHOD_GET, "/api/auth/me")


func fetch_rules() -> Dictionary:
	return await request_json(HTTPClient.METHOD_GET, "/api/rules", null, PackedStringArray(), 2.5)


func fetch_dungeons() -> Dictionary:
	return await request_json(HTTPClient.METHOD_GET, "/api/dungeons")


func fetch_dungeon(dungeon_id: String) -> Dictionary:
	return await request_json(HTTPClient.METHOD_GET, "/api/dungeons/" + dungeon_id)


func validate_layout(dungeon_id: String, tiles: Array) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/dungeons/%s/validate" % dungeon_id,
		{"layout": {"tiles": tiles}, "finalize": false}
	)


func enter_rebuild(dungeon_id: String) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/dungeons/%s/rebuild" % dungeon_id,
		{}
	)


func save_layout(dungeon_id: String, tiles: Array, finalize: bool = false) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_PUT,
		"/api/dungeons/%s/layout" % dungeon_id,
		{"layout": {"tiles": tiles}, "finalize": finalize}
	)


func finalize_dungeon(dungeon_id: String) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/dungeons/%s/finalize" % dungeon_id,
		{}
	)


func launch_raid(dungeon_id: String, consumables: Array = [], seed: int = -1) -> Dictionary:
	var payload: Dictionary = {
		"dungeon_id": dungeon_id,
		"equipped_consumables": consumables,
	}
	if seed >= 0:
		payload["seed"] = seed
	return await request_json(HTTPClient.METHOD_POST, "/api/raids", payload)


func fetch_raids() -> Dictionary:
	return await request_json(HTTPClient.METHOD_GET, "/api/raids")


func fetch_raid(raid_id: String) -> Dictionary:
	return await request_json(HTTPClient.METHOD_GET, "/api/raids/" + raid_id)


func advance_sequence() -> Dictionary:
	return await request_json(HTTPClient.METHOD_POST, "/api/players/advance", {})


func start_interactive_raid(dungeon_id: String, seed: int = -1) -> Dictionary:
	var payload: Dictionary = {"dungeon_id": dungeon_id}
	if seed >= 0:
		payload["seed"] = seed
	return await request_json(HTTPClient.METHOD_POST, "/api/raids/interactive/start", payload)


func complete_interactive_raid(
	raid_id: String,
	outcome: String,
	turns_count: int,
	replay_log: Array,
	used_consumables: Array
) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/raids/%s/complete" % raid_id,
		{
			"outcome": outcome,
			"turns_count": turns_count,
			"replay_log": replay_log,
			"used_consumables": used_consumables,
		}
	)


func abort_interactive_raid(raid_id: String) -> Dictionary:
	return await request_json(HTTPClient.METHOD_POST, "/api/raids/%s/abort" % raid_id, {})


func buy_potion(item_id: String, quantity: int = 1) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/shop/buy-potion",
		{"item_id": item_id, "quantity": quantity}
	)


func buy_gear(gear_id: String) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/shop/buy-gear",
		{"gear_id": gear_id}
	)


func equip_gear(slot: String, gear_id: Variant) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/players/equip-gear",
		{"slot": slot, "gear_id": gear_id}
	)


func recruit_unit(unit_id: String) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/army/recruit",
		{"unit_id": unit_id}
	)


func dismiss_unit(index: int) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/army/dismiss",
		{"index": index}
	)


func claim_bounty(bounty_id: String) -> Dictionary:
	return await request_json(
		HTTPClient.METHOD_POST,
		"/api/bounties/claim",
		{"bounty_id": bounty_id}
	)

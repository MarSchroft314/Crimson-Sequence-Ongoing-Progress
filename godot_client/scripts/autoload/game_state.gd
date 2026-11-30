extends Node

signal auth_changed(logged_in: bool)
signal rules_loaded
signal backend_status_changed(online: bool)
signal dungeons_loaded
signal raids_loaded
signal player_updated
signal open_replay_requested(raid_detail: Dictionary)
signal open_editor_requested(dungeon_detail: Dictionary)
signal open_delve_requested(session: Dictionary)
signal open_hub_requested
signal open_world_map_requested
signal toast_emitted(message: String, kind: String)

var current_player: Dictionary = {}
var rules: Dictionary = {}
var backend_online: bool = false
var dungeons: Array = []
var raids: Array = []
var active_raid: Dictionary = {}
var active_delve: Dictionary = {}
var editing_dungeon: Dictionary = {}
var reduce_shake: bool = false


func is_authenticated() -> bool:
	return not current_player.is_empty() and not ApiClient.access_token.is_empty()


func set_session(auth_data: Dictionary) -> void:
	if auth_data.has("player") and auth_data["player"] is Dictionary:
		current_player = auth_data["player"]
		player_updated.emit()
		auth_changed.emit(true)


func logout() -> void:
	ApiClient.access_token = ""
	current_player = {}
	dungeons = []
	raids = []
	active_raid = {}
	editing_dungeon = {}
	auth_changed.emit(false)


func notify(message: String, kind: String = "info") -> void:
	toast_emitted.emit(message, kind)


func refresh_all_after_login() -> void:
	await load_rules()
	await load_dungeons()
	await load_raids()


func load_rules_cache() -> bool:
	var cache_path := "res://assets/data/rules_cache.json"
	if not FileAccess.file_exists(cache_path):
		return false
	var txt := FileAccess.get_file_as_string(cache_path)
	if txt.is_empty():
		return false
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary and not parsed.is_empty():
		rules = parsed
		rules_loaded.emit()
		return true
	return false


func load_rules() -> bool:
	if rules.is_empty():
		load_rules_cache()
	var res := await ApiClient.fetch_rules()
	if res["ok"] and res["data"] is Dictionary:
		backend_online = true
		rules = res["data"]
		backend_status_changed.emit(true)
		rules_loaded.emit()
		return true
	backend_online = false
	backend_status_changed.emit(false)
	if rules.is_empty():
		if not load_rules_cache():
			notify(str(res["error_message"]), "error")
	return false


func load_dungeons() -> bool:
	var res := await ApiClient.fetch_dungeons()
	if res["ok"] and res["data"] is Array:
		dungeons = res["data"]
		dungeons_loaded.emit()
		return true
	notify(str(res["error_message"]), "error")
	return false


func load_raids() -> bool:
	var res := await ApiClient.fetch_raids()
	if res["ok"] and res["data"] is Array:
		raids = res["data"]
		raids_loaded.emit()
		return true
	return false


func refresh_player() -> void:
	var res := await ApiClient.fetch_me()
	if res["ok"] and res["data"] is Dictionary:
		current_player = res["data"]
		player_updated.emit()


func pathway_name(pathway_id: String) -> String:
	var pathways: Dictionary = rules.get("pathways", {})
	if pathways.has(pathway_id):
		return str(pathways[pathway_id].get("name", pathway_id))
	return pathway_id


func sequence_info(pathway_id: String, seq_level: int) -> Dictionary:
	var pathways: Dictionary = rules.get("pathways", {})
	if not pathways.has(pathway_id):
		return {}
	var seqs: Dictionary = pathways[pathway_id].get("sequences", {})
	var key := str(seq_level)
	if seqs.has(key):
		return seqs[key]
	if seqs.has(seq_level):
		return seqs[seq_level]
	return {}


func sequence_title(pathway_id: String, seq_level: int) -> String:
	var info := sequence_info(pathway_id, seq_level)
	return str(info.get("title", "Sequence %d" % seq_level))


func guardian_info(entity_id: String) -> Dictionary:
	return rules.get("guardians", {}).get(entity_id, {})


func trap_info(entity_id: String) -> Dictionary:
	return rules.get("traps", {}).get(entity_id, {})


func artifact_info(entity_id: String) -> Dictionary:
	return rules.get("artifacts", {}).get(entity_id, {})


func consumable_info(item_id: String) -> Dictionary:
	return rules.get("consumables", {}).get(item_id, {})


func crest_info(crest_id: String) -> Dictionary:
	var crests: Array = rules.get("character_creation", {}).get("crests", [])
	for c in crests:
		if str(c.get("id", "")) == crest_id:
			return c
	return {}


func gold() -> int:
	return int(current_player.get("gold", 0))


func army_roster() -> Array:
	var r: Variant = current_player.get("army_roster", [])
	return r if r is Array else []


func army_unit_info(unit_id: String) -> Dictionary:
	return rules.get("army_units", {}).get(unit_id, {})


func gear_info(gear_id: String) -> Dictionary:
	return rules.get("gear", {}).get(gear_id, {})


func npc_info(npc_id: String) -> Dictionary:
	return rules.get("npcs", {}).get(npc_id, {})


func bounty_info(bounty_id: String) -> Dictionary:
	return rules.get("bounties", {}).get(bounty_id, {})

extends Node

var _cache: Dictionary = {}


func tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path]
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			_cache[path] = t
			return t
	return null


func tile(name: String) -> Texture2D:
	return tex("res://assets/sprites/tiles/%s.png" % name)


func tile_sheet(name: String) -> Texture2D:
	var s := tex("res://assets/sprites/tiles/%s_sheet.png" % name)
	return s if s != null else tile(name)


func monster(entity_id: String) -> Texture2D:
	return tex("res://assets/sprites/monsters/%s.png" % entity_id)


func monster_sheet(entity_id: String) -> Texture2D:
	var s := tex("res://assets/sprites/monsters/%s_sheet.png" % entity_id)
	return s if s != null else monster(entity_id)


func army(unit_id: String) -> Texture2D:
	return tex("res://assets/sprites/army/%s.png" % unit_id)


func army_sheet(unit_id: String) -> Texture2D:
	var s := tex("res://assets/sprites/army/%s_sheet.png" % unit_id)
	return s if s != null else army(unit_id)


func npc(npc_id: String) -> Texture2D:
	return tex("res://assets/sprites/npcs/%s.png" % npc_id)


func npc_sheet(npc_id: String) -> Texture2D:
	var s := tex("res://assets/sprites/npcs/%s_sheet.png" % npc_id)
	return s if s != null else npc(npc_id)


func portrait(char_id: String) -> Texture2D:
	return tex("res://assets/sprites/portraits/%s.png" % char_id)


func portrait_anim(char_id: String) -> Texture2D:
	var s := tex("res://assets/sprites/portraits/%s_anim.png" % char_id)
	return s if s != null else portrait(char_id)


func tarot(pathway_id: String) -> Texture2D:
	return tex("res://assets/sprites/tarot/%s.png" % pathway_id)


func ui(ui_name: String) -> Texture2D:
	return tex("res://assets/sprites/ui/%s.png" % ui_name)


func potion(item_id: String) -> Texture2D:
	return tex("res://assets/sprites/items/potion_%s.png" % item_id)


func gear(gear_id: String) -> Texture2D:
	return tex("res://assets/sprites/items/gear_%s.png" % gear_id)


func trap(trap_id: String) -> Texture2D:
	return tex("res://assets/sprites/items/trap_%s.png" % trap_id)


func artifact(art_id: String) -> Texture2D:
	return tex("res://assets/sprites/items/artifact_%s.png" % art_id)


func pathway_hero(pathway_id: String) -> Texture2D:
	var p := pathway_id if not pathway_id.is_empty() else "crimson_vanguard"
	return tex("res://assets/sprites/hero/pathway_%s.png" % p)


func pathway_hero_sheet(pathway_id: String) -> Texture2D:
	var p := pathway_id if not pathway_id.is_empty() else "crimson_vanguard"
	return tex("res://assets/sprites/hero/pathway_%s_sheet.png" % p)


func hero_preset_sheet(preset_key: String) -> Texture2D:
	if preset_key.is_empty():
		return null
	return tex("res://assets/sprites/hero/hero_preset_%s_sheet.png" % preset_key)


func hero_portrait(pathway_id: String, username: String = "") -> Texture2D:
	var u := username.to_lower()
	if u.contains("alger") or pathway_id == "storm_sovereign":
		var ap := portrait_anim("hero_portrait_alger")
		if ap != null and ap.get_width() >= 256:
			var at := AtlasTexture.new()
			at.atlas = ap
			at.region = Rect2(0, 0, ap.get_height(), ap.get_height())
			return at
	if u.contains("klein") or pathway_id == "veil_of_mirrors" or pathway_id == "crimson_vanguard":
		var kp := ui("hero_portrait_klein")
		if kp != null:
			return kp
	return pathway_hero(pathway_id)


func rack_potion(slot_idx: int) -> Texture2D:
	return tex("res://assets/sprites/items/rack_potion_%d.png" % clampi(slot_idx, 1, 4))


func hero_body(pathway_id: String) -> Texture2D:
	var ph := pathway_hero(pathway_id)
	if ph != null:
		return ph
	var p := pathway_id if not pathway_id.is_empty() else "crimson_vanguard"
	return tex("res://assets/sprites/hero/hero_%s.png" % p)


func hero_sheet(pathway_id: String, coat_id: String = "crimson") -> Texture2D:
	var p := pathway_id if not pathway_id.is_empty() else "crimson_vanguard"
	var phs := pathway_hero_sheet(p)
	if phs != null:
		return phs
	var c := coat_id if not coat_id.is_empty() else "crimson"
	var s := tex("res://assets/sprites/hero/hero_%s_%s_sheet.png" % [p, c])
	if s != null:
		return s
	var fallback := tex("res://assets/sprites/hero/hero_%s_crimson_sheet.png" % p)
	return fallback if fallback != null else hero_body(p)


func hero_hat(hat_id: String) -> Texture2D:
	if hat_id.is_empty():
		return null
	return tex("res://assets/sprites/hero/hat_%s.png" % hat_id)


func hat_sheet(hat_id: String) -> Texture2D:
	if hat_id.is_empty():
		return null
	var s := tex("res://assets/sprites/hero/hat_%s_sheet.png" % hat_id)
	return s if s != null else hero_hat(hat_id)


func hero_weapon(weapon_id: String) -> Texture2D:
	if weapon_id.is_empty():
		return null
	return tex("res://assets/sprites/hero/wpn_%s.png" % weapon_id)


func vfx_sheet(vfx_name: String) -> Texture2D:
	return tex("res://assets/sprites/vfx/%s_sheet.png" % vfx_name)

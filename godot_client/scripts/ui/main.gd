extends Control

const AuthScene := preload("res://scenes/auth_character_creation.tscn")
const SanctumHubScene := preload("res://scenes/sanctum_hub.tscn")
const WorldMapScene := preload("res://scenes/world_map.tscn")
const EditorScene := preload("res://scenes/dungeon_editor.tscn")
const DelveScene := preload("res://scenes/roguelike_delve.tscn")
const ReplayScene := preload("res://scenes/raid_replay_viewer.tscn")
const GrimoireScene := preload("res://scenes/grimoire_codex.tscn")
const AdvancementModalScript := preload("res://scripts/ui/advancement_dialog.gd")

var _top_hud: PanelContainer
var _hud_tarot_tex: TextureRect
var _hud_crest: OccultSigil
var _hud_hero_tex: TextureRect
var _hud_identity: Label
var _hud_chars: Label
var _advance_btn: Button
var _war_council_btn: Button

var _nav_buttons: Dictionary = {}
var _screen_host: Control
var _screens: Dictionary = {}
var _active_tab: String = "hub"

var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_timer: Timer

var _modal_backdrop: CenterContainer
var _adv_modal: PanelContainer


func _ready() -> void:
	visible = true
	theme = OccultTheme.app_theme
	_build_shell()

	GameState.auth_changed.connect(_on_auth_changed)
	GameState.player_updated.connect(_refresh_hud)
	GameState.toast_emitted.connect(_show_toast)
	GameState.open_replay_requested.connect(func(_r: Dictionary) -> void:
		_switch_screen("replay")
	)
	GameState.open_editor_requested.connect(func(_d: Dictionary) -> void:
		_switch_screen("editor")
	)
	GameState.open_delve_requested.connect(func(session: Dictionary) -> void:
		if _screens.has("delve"):
			_screens["delve"].start_delve(session)
			_switch_screen("delve")
	)
	GameState.open_hub_requested.connect(func() -> void:
		await _abort_delve_if_needed()
		_switch_screen("hub")
	)
	GameState.open_world_map_requested.connect(func() -> void:
		await _abort_delve_if_needed()
		_switch_screen("world")
	)

	_on_auth_changed(GameState.is_authenticated())


func _build_shell() -> void:
	var bg := ColorRect.new()
	bg.color = OccultTheme.BG_OBSIDIAN
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# Persistent Occult Victorian Top HUD
	_top_hud = PanelContainer.new()
	_top_hud.visible = false
	_top_hud.add_theme_stylebox_override("panel", OccultTheme.make_header_banner_style(14, 6))
	root.add_child(_top_hud)

	var hud_hb := HBoxContainer.new()
	hud_hb.add_theme_constant_override("separation", 8)
	_top_hud.add_child(hud_hb)

	_hud_tarot_tex = TextureRect.new()
	_hud_tarot_tex.custom_minimum_size = Vector2(28, 36)
	_hud_tarot_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_tarot_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hud_tarot_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud_hb.add_child(_hud_tarot_tex)

	_hud_crest = OccultSigil.new()
	_hud_crest.custom_minimum_size = Vector2(34, 34)
	hud_hb.add_child(_hud_crest)

	_hud_hero_tex = TextureRect.new()
	_hud_hero_tex.custom_minimum_size = Vector2(36, 36)
	_hud_hero_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_hero_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hud_hero_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud_hb.add_child(_hud_hero_tex)

	var id_vb := VBoxContainer.new()
	hud_hb.add_child(id_vb)
	_hud_identity = Label.new()
	_hud_identity.add_theme_font_size_override("font_size", 14)
	_hud_identity.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	id_vb.add_child(_hud_identity)
	_hud_chars = Label.new()
	_hud_chars.add_theme_font_size_override("font_size", 11)
	_hud_chars.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	id_vb.add_child(_hud_chars)

	_advance_btn = Button.new()
	_advance_btn.text = "Advance"
	_advance_btn.pressed.connect(func() -> void:
		_modal_backdrop.visible = true
		_adv_modal.open_modal()
	)
	hud_hb.add_child(_advance_btn)

	_war_council_btn = Button.new()
	_war_council_btn.text = "War Council"
	_war_council_btn.tooltip_text = "Open Captain Dunn's Allied Army selector (8 Units across 4 Factions)"
	OccultTheme.style_gold_button(_war_council_btn)
	_war_council_btn.pressed.connect(func() -> void:
		await _abort_delve_if_needed()
		_switch_screen("hub")
		var hub: Variant = _screens.get("hub")
		if hub != null and hub.has_method("_open_npc_modal"):
			hub._open_npc_modal("captain_dunn")
	)
	hud_hb.add_child(_war_council_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_hb.add_child(spacer)

	for tab_spec in [
		["hub", "Sanctum"],
		["world", "World Map"],
		["editor", "Editor"],
		["replay", "Replay"],
		["grimoire", "Grimoire"],
	]:
		var key: String = tab_spec[0]
		var btn := Button.new()
		btn.text = tab_spec[1]
		btn.pressed.connect(func() -> void:
			await _abort_delve_if_needed()
			_switch_screen(key)
		)
		hud_hb.add_child(btn)
		_nav_buttons[key] = btn

	var reset_btn := Button.new()
	reset_btn.text = "Reset"
	reset_btn.pressed.connect(_on_reset_demo)
	hud_hb.add_child(reset_btn)

	var logout_btn := Button.new()
	logout_btn.text = "Logout"
	logout_btn.pressed.connect(func() -> void:
		await _abort_delve_if_needed()
		GameState.logout()
	)
	hud_hb.add_child(logout_btn)

	# Screen Host
	_screen_host = Control.new()
	_screen_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_screen_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_screen_host)

	var auth_inst := AuthScene.instantiate()
	var hub_inst := SanctumHubScene.instantiate()
	var world_inst := WorldMapScene.instantiate()
	var editor_inst := EditorScene.instantiate()
	var delve_inst := DelveScene.instantiate()
	var replay_inst := ReplayScene.instantiate()
	var grimoire_inst := GrimoireScene.instantiate()

	hub_inst.open_advancement_requested.connect(func() -> void:
		_modal_backdrop.visible = true
		_adv_modal.open_modal()
	)
	hub_inst.open_editor_requested.connect(func() -> void:
		if GameState.editing_dungeon.is_empty():
			var pid := str(GameState.current_player.get("id", ""))
			for d in GameState.dungeons:
				if str(d.get("owner_id", "")) == pid:
					var did := str(d.get("id", ""))
					var res: Dictionary = await ApiClient.fetch_dungeon(did) if str(d.get("state", "")) == "REBUILDING" else await ApiClient.enter_rebuild(did)
					if bool(res.get("ok", false)):
						GameState.editing_dungeon = res["data"]
						await GameState.load_dungeons()
						editor_inst.load_dungeon(res["data"])
					else:
						GameState.notify(str(res.get("error_message", "Could not enter Sanctum rebuild.")), "error")
						return
					break
		_switch_screen("editor")
	)
	hub_inst.open_world_map_requested.connect(func() -> void:
		_switch_screen("world")
	)

	editor_inst.back_to_map_requested.connect(func() -> void:
		_switch_screen("world")
	)
	replay_inst.back_to_map_requested.connect(func() -> void:
		_switch_screen("world")
	)
	replay_inst.enter_rebuild_requested.connect(func(did: String) -> void:
		var res := await ApiClient.enter_rebuild(did)
		if res["ok"]:
			GameState.editing_dungeon = res["data"]
			await GameState.load_dungeons()
			_switch_screen("editor")
			editor_inst.load_dungeon(res["data"])
		else:
			GameState.notify(str(res["error_message"]), "error")
	)

	delve_inst.delve_finished_to_hub.connect(func() -> void:
		_switch_screen("hub")
	)
	delve_inst.delve_conquered_to_editor.connect(func(did: String) -> void:
		var res := await ApiClient.enter_rebuild(did)
		if res["ok"]:
			GameState.editing_dungeon = res["data"]
			await GameState.load_dungeons()
			_switch_screen("editor")
			editor_inst.load_dungeon(res["data"])
		else:
			GameState.notify(str(res["error_message"]), "error")
			_switch_screen("world")
	)

	_screens = {
		"auth": auth_inst,
		"hub": hub_inst,
		"world": world_inst,
		"editor": editor_inst,
		"delve": delve_inst,
		"replay": replay_inst,
		"grimoire": grimoire_inst,
	}
	for k in _screens.keys():
		var node: Control = _screens[k]
		node.visible = false
		_screen_host.add_child(node)

	# Modal Backdrop for Sequence Advancement
	_modal_backdrop = CenterContainer.new()
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.visible = false
	_modal_backdrop.z_index = 40
	add_child(_modal_backdrop)

	_adv_modal = PanelContainer.new()
	_adv_modal.set_script(AdvancementModalScript)
	_adv_modal.visibility_changed.connect(func() -> void:
		if not _adv_modal.visible:
			_modal_backdrop.visible = false
	)
	_modal_backdrop.add_child(_adv_modal)

	# Toast Notification Banner
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.z_index = 50
	_toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_toast_panel.offset_left = -460
	_toast_panel.offset_top = -78
	_toast_panel.offset_right = -24
	_toast_panel.offset_bottom = -20
	add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_panel.add_child(_toast_lbl)

	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void:
		_toast_panel.visible = false
	)
	add_child(_toast_timer)


func _abort_delve_if_needed() -> void:
	if _active_tab == "delve" and _screens.has("delve"):
		await _screens["delve"].abort_if_active()


func _on_auth_changed(logged_in: bool) -> void:
	_top_hud.visible = logged_in
	if logged_in:
		_refresh_hud()
		await GameState.refresh_all_after_login()
		_refresh_hud()
		_switch_screen("hub")
	else:
		_switch_screen("auth")


func _switch_screen(screen_key: String) -> void:
	_active_tab = screen_key
	for k in _screens.keys():
		_screens[k].visible = (str(k) == screen_key)
	for k in _nav_buttons.keys():
		var btn: Button = _nav_buttons[k]
		if str(k) == screen_key:
			OccultTheme.style_gold_button(btn)
		else:
			btn.remove_theme_stylebox_override("normal")
			btn.remove_theme_color_override("font_color")


func _refresh_hud() -> void:
	if not GameState.is_authenticated():
		return
	var p := GameState.current_player
	var pid := str(p.get("pathway_id", "crimson_vanguard"))
	var seq := int(p.get("sequence_level", 9))
	var chars := int(p.get("characteristics_count", 0))
	var echoes := int(p.get("gold", 0))
	var army_count: int = p.get("army_roster", []).size()
	var app_cfg: Dictionary = p.get("appearance_json", {})
	var coat_id := str(app_cfg.get("coat", "crimson"))
	if _hud_tarot_tex != null:
		_hud_tarot_tex.texture = SpriteBank.tarot(pid)
	var htex := SpriteBank.pathway_hero_sheet(pid)
	if htex == null:
		htex = SpriteBank.hero_sheet(pid, coat_id)
	if htex != null and _hud_hero_tex != null:
		if htex.get_width() >= 128:
			var atlas := AtlasTexture.new()
			atlas.atlas = htex
			atlas.region = Rect2(0, 0, htex.get_height(), htex.get_height())
			_hud_hero_tex.texture = atlas
		else:
			_hud_hero_tex.texture = htex
	_hud_crest.configure("crest", str(p.get("crest_id", "scarlet_eye")), OccultTheme.pathway_color(pid))
	_hud_identity.text = "%s  ·  Seq %d (%s)" % [
		str(p.get("username", "")),
		seq,
		GameState.sequence_title(pid, seq),
	]
	_hud_chars.text = "%s | Echoes: %d | Army: %d/4 | Chars: %d | Relics: %d" % [
		GameState.pathway_name(pid),
		echoes,
		army_count,
		chars,
		p.get("artifact_inventory", []).size(),
	]

	if seq > 7:
		var nxt := GameState.sequence_info(pid, seq - 1)
		var req := int(nxt.get("characteristics_required", 2))
		if chars >= req:
			_advance_btn.text = "Advance Seq %d!" % (seq - 1)
			OccultTheme.style_gold_button(_advance_btn)
		else:
			_advance_btn.text = "Adv (%d/%d)" % [chars, req]
			_advance_btn.remove_theme_stylebox_override("normal")
	else:
		_advance_btn.text = "Seq 7 (Apex)"
		_advance_btn.remove_theme_stylebox_override("normal")


func _on_reset_demo() -> void:
	await _abort_delve_if_needed()
	var res := await ApiClient.demo_reset()
	if not res["ok"]:
		GameState.notify(str(res["error_message"]), "error")
		return
	GameState.set_session(res["data"])
	GameState.notify("Seeded demo world restored cleanly.", "info")


func _show_toast(message: String, kind: String) -> void:
	var border := OccultTheme.BORDER_GOLD
	var bg := OccultTheme.BG_ELEVATED
	var fg := OccultTheme.TEXT_PARCHMENT
	if kind == "error":
		border = OccultTheme.CRIMSON_BRIGHT
		bg = OccultTheme.CRIMSON_DARK
		fg = Color("#fecaca")
	elif kind == "success":
		border = OccultTheme.EMERALD
		bg = Color("#0c241b")
		fg = Color("#a7f3d0")
	elif kind == "warning":
		border = OccultTheme.AMBER
		bg = Color("#24190c")
		fg = Color("#fde68a")
	_toast_panel.add_theme_stylebox_override("panel", OccultTheme.make_card_style(border, bg, 2, 12))
	_toast_lbl.add_theme_color_override("font_color", fg)
	_toast_lbl.text = message
	_toast_panel.visible = true
	_toast_timer.start(4.5)

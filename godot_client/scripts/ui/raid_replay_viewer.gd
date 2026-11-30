extends Control

signal enter_rebuild_requested(dungeon_id: String)
signal back_to_map_requested

const GRID_W := 10
const GRID_H := 10
const CELL_PX := 52
const GAP_PX := 3

var _raid: Dictionary = {}
var _events: Array = []
var _current_idx: int = 0
var _playing: bool = false
var _speed_mult: float = 1.0
var _tick_accum: float = 0.0

var _grid_tiles: Dictionary = {}  # Vector2i -> tile dict from RAID_START
var _cell_nodes: Dictionary = {}  # Vector2i -> {panel, sigil, hp_bar}
var _guardian_states: Dictionary = {}  # id -> {x, y, hp, max_hp, tier, name}
var _spent_traps: Dictionary = {}  # Vector2i -> true
var _raider_pos: Vector2i = Vector2i.ZERO
var _raider_tween: Tween

var _title_lbl: Label
var _seed_lbl: Label
var _outcome_badge: Label
var _rewards_banner: PanelContainer
var _rewards_lbl: Label
var _rebuild_cta_btn: Button

var _shake_pivot: Control
var _grid_holder: Control
var _grid_container: GridContainer
var _raider_token: OccultSigil
var _vignette_rect: ColorRect
var _camera_juice: CameraJuice

var _attacker_hp_lbl: Label
var _attacker_hp_bar: ProgressBar
var _core_hp_lbl: Label
var _core_hp_bar: ProgressBar
var _corr_lbl: Label
var _chronicle_list: VBoxContainer
var _chronicle_scroll: ScrollContainer
var _chronicle_rows: Array[Label] = []

var _play_btn: Button
var _step_lbl: Label
var _scrubber: HSlider
var _speed_btn: Button
var _shake_toggle: CheckBox


func _ready() -> void:
	_build_ui()
	GameState.open_replay_requested.connect(load_raid)
	if not GameState.active_raid.is_empty():
		load_raid(GameState.active_raid)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# Top Header Bar
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_SURFACE, 1, 12))
	root.add_child(top_card)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 12)
	top_card.add_child(top_hb)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(title_vb)

	_title_lbl = Label.new()
	_title_lbl.text = "SIEGE CHRONICLE"
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_title_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	title_vb.add_child(_title_lbl)

	_seed_lbl = Label.new()
	_seed_lbl.text = "Deterministic Seed: —"
	_seed_lbl.add_theme_font_size_override("font_size", 12)
	_seed_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	title_vb.add_child(_seed_lbl)

	_outcome_badge = Label.new()
	_outcome_badge.text = "—"
	top_hb.add_child(_outcome_badge)

	var back_btn := Button.new()
	back_btn.text = "Back to World Map"
	back_btn.pressed.connect(func() -> void:
		_playing = false
		back_to_map_requested.emit()
	)
	top_hb.add_child(back_btn)

	# Victory / Conquest Rewards Banner
	_rewards_banner = PanelContainer.new()
	_rewards_banner.visible = false
	_rewards_banner.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_BRIGHT, Color("#1f1910"), 2, 12))
	root.add_child(_rewards_banner)

	var rew_hb := HBoxContainer.new()
	rew_hb.add_theme_constant_override("separation", 14)
	_rewards_banner.add_child(rew_hb)

	_rewards_lbl = Label.new()
	_rewards_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rewards_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rewards_lbl.add_theme_color_override("font_color", Color("#f7e7be"))
	rew_hb.add_child(_rewards_lbl)

	_rebuild_cta_btn = Button.new()
	_rebuild_cta_btn.text = "ENTER REBUILD MODE"
	OccultTheme.style_gold_button(_rebuild_cta_btn)
	_rebuild_cta_btn.pressed.connect(func() -> void:
		_playing = false
		enter_rebuild_requested.emit(str(_raid.get("dungeon_id", "")))
	)
	rew_hb.add_child(_rebuild_cta_btn)

	# Main Split: Left Grid Arena | Right Vitals & Chronicle
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)

	var arena_col := VBoxContainer.new()
	arena_col.add_theme_constant_override("separation", 10)
	body.add_child(arena_col)

	var grid_frame := PanelContainer.new()
	var board_px := GRID_W * CELL_PX + (GRID_W - 1) * GAP_PX
	grid_frame.custom_minimum_size = Vector2(board_px + 28, board_px + 28)
	grid_frame.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD, OccultTheme.BG_SURFACE, 1, 14))
	arena_col.add_child(grid_frame)

	_shake_pivot = Control.new()
	_shake_pivot.custom_minimum_size = Vector2(board_px, board_px)
	grid_frame.add_child(_shake_pivot)

	_grid_holder = Control.new()
	_grid_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shake_pivot.add_child(_grid_holder)

	_grid_container = GridContainer.new()
	_grid_container.columns = GRID_W
	_grid_container.add_theme_constant_override("h_separation", GAP_PX)
	_grid_container.add_theme_constant_override("v_separation", GAP_PX)
	_grid_holder.add_child(_grid_container)

	for y in GRID_H:
		for x in GRID_W:
			var cell := PanelContainer.new()
			cell.custom_minimum_size = Vector2(CELL_PX, CELL_PX)
			cell.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_TILE, 1, 2, 2))
			var overlay := Control.new()
			overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
			cell.add_child(overlay)

			var bg_tex := TextureRect.new()
			bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
			bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			bg_tex.stretch_mode = TextureRect.STRETCH_SCALE
			bg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			overlay.add_child(bg_tex)

			var prop_tex := TextureRect.new()
			prop_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
			prop_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			prop_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			prop_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			prop_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			overlay.add_child(prop_tex)

			var sig := OccultSigil.new()
			sig.set_anchors_preset(Control.PRESET_FULL_RECT)
			overlay.add_child(sig)

			var hp := ProgressBar.new()
			hp.visible = false
			hp.show_percentage = false
			hp.custom_minimum_size = Vector2(CELL_PX - 8, 5)
			hp.position = Vector2(2, CELL_PX - 9)
			var f_sb := StyleBoxFlat.new()
			f_sb.bg_color = OccultTheme.CRIMSON_BRIGHT
			hp.add_theme_stylebox_override("fill", f_sb)
			overlay.add_child(hp)

			_grid_container.add_child(cell)
			_cell_nodes[Vector2i(x, y)] = {"panel": cell, "bg_tex": bg_tex, "prop_tex": prop_tex, "sigil": sig, "hp_bar": hp}

	_raider_token = OccultSigil.new()
	_raider_token.custom_minimum_size = Vector2(CELL_PX, CELL_PX)
	_raider_token.size = Vector2(CELL_PX, CELL_PX)
	_raider_token.z_index = 15
	_raider_token.configure("raider", "raider", OccultTheme.BORDER_GOLD_BRIGHT)
	_grid_holder.add_child(_raider_token)

	# Occult Vignette Shader Overlay
	_vignette_rect = ColorRect.new()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.z_index = 20
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/occult_vignette.gdshader")
	mat.set_shader_parameter("corruption_intensity", 0.0)
	_vignette_rect.material = mat
	_grid_holder.add_child(_vignette_rect)

	_camera_juice = CameraJuice.new()
	add_child(_camera_juice)
	_camera_juice.call_deferred("bind_target", _shake_pivot)

	# Playback Controls Bar
	var ctrl_card := PanelContainer.new()
	ctrl_card.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_SURFACE, 1, 10))
	arena_col.add_child(ctrl_card)

	var ctrl_vb := VBoxContainer.new()
	ctrl_vb.add_theme_constant_override("separation", 8)
	ctrl_card.add_child(ctrl_vb)

	var btn_hb := HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 8)
	ctrl_vb.add_child(btn_hb)

	var restart_btn := Button.new()
	restart_btn.text = "|<"
	restart_btn.pressed.connect(func() -> void:
		_playing = false
		_seek_to(0, false)
	)
	btn_hb.add_child(restart_btn)

	var back_step_btn := Button.new()
	back_step_btn.text = "< Step"
	back_step_btn.pressed.connect(func() -> void:
		_playing = false
		_seek_to(maxi(0, _current_idx - 1), false)
	)
	btn_hb.add_child(back_step_btn)

	_play_btn = Button.new()
	_play_btn.text = "Play"
	OccultTheme.style_gold_button(_play_btn)
	_play_btn.pressed.connect(_toggle_play)
	btn_hb.add_child(_play_btn)

	var fwd_step_btn := Button.new()
	fwd_step_btn.text = "Step >"
	fwd_step_btn.pressed.connect(func() -> void:
		_playing = false
		_advance_one_step()
	)
	btn_hb.add_child(fwd_step_btn)

	_speed_btn = Button.new()
	_speed_btn.text = "1x"
	_speed_btn.pressed.connect(_cycle_speed)
	btn_hb.add_child(_speed_btn)

	_shake_toggle = CheckBox.new()
	_shake_toggle.text = "Reduce Shake"
	_shake_toggle.toggled.connect(func(v: bool) -> void:
		GameState.reduce_shake = v
	)
	btn_hb.add_child(_shake_toggle)

	_step_lbl = Label.new()
	_step_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_step_lbl.text = "Event 0 / 0"
	btn_hb.add_child(_step_lbl)

	_scrubber = HSlider.new()
	_scrubber.min_value = 0
	_scrubber.max_value = 0
	_scrubber.step = 1
	_scrubber.value_changed.connect(func(val: float) -> void:
		var idx := int(val)
		if idx != _current_idx:
			_playing = false
			_seek_to(idx, false)
	)
	ctrl_vb.add_child(_scrubber)

	# Right Column: HP Vitals & Occult Chronicle
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 12)
	body.add_child(right_col)

	var vitals_card := PanelContainer.new()
	vitals_card.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_ELEVATED, 1, 14))
	right_col.add_child(vitals_card)

	var vitals_vb := VBoxContainer.new()
	vitals_vb.add_theme_constant_override("separation", 8)
	vitals_card.add_child(vitals_vb)

	_attacker_hp_lbl = Label.new()
	_attacker_hp_lbl.text = "Raider HP: —"
	vitals_vb.add_child(_attacker_hp_lbl)

	_attacker_hp_bar = ProgressBar.new()
	_attacker_hp_bar.custom_minimum_size = Vector2(0, 14)
	_attacker_hp_bar.show_percentage = false
	var a_fill := StyleBoxFlat.new()
	a_fill.bg_color = OccultTheme.EMERALD
	_attacker_hp_bar.add_theme_stylebox_override("fill", a_fill)
	vitals_vb.add_child(_attacker_hp_bar)

	_core_hp_lbl = Label.new()
	_core_hp_lbl.text = "Dungeon Core HP: —"
	vitals_vb.add_child(_core_hp_lbl)

	_core_hp_bar = ProgressBar.new()
	_core_hp_bar.custom_minimum_size = Vector2(0, 14)
	_core_hp_bar.show_percentage = false
	vitals_vb.add_child(_core_hp_bar)

	_corr_lbl = Label.new()
	_corr_lbl.text = "Sanctum Corruption: —"
	_corr_lbl.add_theme_font_size_override("font_size", 13)
	vitals_vb.add_child(_corr_lbl)

	var log_card := PanelContainer.new()
	log_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_card.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_SURFACE, 1, 12))
	right_col.add_child(log_card)

	var log_vb := VBoxContainer.new()
	log_vb.add_theme_constant_override("separation", 6)
	log_card.add_child(log_vb)

	var log_hdr := Label.new()
	log_hdr.text = "OCCULT BATTLE CHRONICLE"
	log_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	log_vb.add_child(log_hdr)

	_chronicle_scroll = ScrollContainer.new()
	_chronicle_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chronicle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_vb.add_child(_chronicle_scroll)

	_chronicle_list = VBoxContainer.new()
	_chronicle_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chronicle_list.add_theme_constant_override("separation", 4)
	_chronicle_scroll.add_child(_chronicle_list)


func load_raid(raid_detail: Dictionary) -> void:
	_raid = raid_detail.duplicate(true)
	_events = list_or_empty(_raid.get("replay_log_json", []))
	_playing = false
	_tick_accum = 0.0

	var outcome := str(_raid.get("outcome", "DEFEAT"))
	_title_lbl.text = "%s  vs  %s" % [str(_raid.get("attacker_username", "Raider")), str(_raid.get("dungeon_name", "Sanctum"))]
	_seed_lbl.text = "Deterministic Seed: %s   |   Total Ticks: %d   |   Events: %d" % [
		str(_raid.get("seed", 0)),
		int(_raid.get("turns_count", 0)),
		_events.size(),
	]

	var o_col := OccultTheme.BORDER_GOLD_BRIGHT if outcome == "VICTORY" else OccultTheme.CRIMSON_BRIGHT
	_outcome_badge.text = "VICTORY · OCCUPIED" if outcome == "VICTORY" else "DEFEAT · REPELLED"
	OccultTheme.style_badge(_outcome_badge, o_col, Color(o_col.r, o_col.g, o_col.b, 0.16), o_col)

	var rewards: Dictionary = _raid.get("rewards_json", {})
	if outcome == "VICTORY":
		var arts: Array = rewards.get("looted_artifacts", [])
		var art_names: Array[String] = []
		for aid in arts:
			var a_info := GameState.artifact_info(str(aid))
			art_names.append(str(a_info.get("name", aid)))
		var cons: Dictionary = rewards.get("looted_consumables", {})
		var cons_parts: Array[String] = []
		for cid in cons.keys():
			var c_info := GameState.consumable_info(str(cid))
			cons_parts.append("%dx %s" % [int(cons[cid]), str(c_info.get("name", cid))])
		_rewards_lbl.text = "CONQUEST COMPLETE! Ownership transferred to OCCUPIED. Rewards: +%d Beyonder Characteristics%s%s" % [
			int(rewards.get("characteristics_gained", 0)),
			" · Looted Artifacts: %s" % ", ".join(art_names) if not art_names.is_empty() else "",
			" · Relics: %s" % ", ".join(cons_parts) if not cons_parts.is_empty() else "",
		]
		var my_id := str(GameState.current_player.get("id", ""))
		_rebuild_cta_btn.visible = (str(_raid.get("attacker_id", "")) == my_id)
		_rewards_banner.visible = true
	else:
		_rewards_banner.visible = false

	# Populate Chronicle rows
	for c in _chronicle_list.get_children():
		c.queue_free()
	_chronicle_rows.clear()
	for i in _events.size():
		var ev: Dictionary = _events[i]
		var row := Label.new()
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_theme_font_size_override("font_size", 13)
		row.text = "[T%02d] %s" % [int(ev.get("tick", 0)), str(ev.get("message", ""))]
		_chronicle_list.add_child(row)
		_chronicle_rows.append(row)

	_scrubber.max_value = max(0, _events.size() - 1)
	_seek_to(0, false)
	if _events.size() > 1:
		_playing = true
		_play_btn.text = "Pause"


func list_or_empty(v: Variant) -> Array:
	return v if v is Array else []


func _toggle_play() -> void:
	if _events.is_empty():
		return
	if _current_idx >= _events.size() - 1:
		_seek_to(0, false)
	_playing = not _playing
	_play_btn.text = "Pause" if _playing else "Play"


func _cycle_speed() -> void:
	if is_equal_approx(_speed_mult, 1.0):
		_speed_mult = 2.0
	elif is_equal_approx(_speed_mult, 2.0):
		_speed_mult = 4.0
	elif is_equal_approx(_speed_mult, 4.0):
		_speed_mult = 0.5
	else:
		_speed_mult = 1.0
	_speed_btn.text = "%sx" % str(_speed_mult)


func _process(delta: float) -> void:
	if not _playing or _events.is_empty():
		return
	_tick_accum += delta * _speed_mult
	var step_interval := 0.38
	if _tick_accum >= step_interval:
		_tick_accum -= step_interval
		_advance_one_step()


func _advance_one_step() -> void:
	if _current_idx + 1 >= _events.size():
		_playing = false
		_play_btn.text = "Play"
		return
	_seek_to(_current_idx + 1, true)


func _seek_to(target_idx: int, animate_fx: bool) -> void:
	if _events.is_empty():
		return
	target_idx = clampi(target_idx, 0, _events.size() - 1)

	# Reconstruct exact state from event 0..target_idx for scrub consistency
	_grid_tiles.clear()
	_guardian_states.clear()
	_spent_traps.clear()

	var start_ev: Dictionary = _events[0]
	var layout: Dictionary = start_ev.get("layout", {})
	for t in layout.get("tiles", []):
		var p := Vector2i(int(t.get("x", 0)), int(t.get("y", 0)))
		_grid_tiles[p] = t
	for g in start_ev.get("guardians", []):
		_guardian_states[str(g.get("id", ""))] = g.duplicate(true)

	var pos0: Array = start_ev.get("position", [0, 0])
	_raider_pos = Vector2i(int(pos0[0]), int(pos0[1]))

	for i in range(1, target_idx + 1):
		var ev: Dictionary = _events[i]
		var ev_type := str(ev.get("type", ""))
		var p_arr: Variant = ev.get("position", null)
		if p_arr is Array and p_arr.size() == 2:
			var ep := Vector2i(int(p_arr[0]), int(p_arr[1]))
			if ev_type == "MOVE" or ev_type == "RAID_START":
				_raider_pos = ep
			elif ev_type == "TRAP_TRIGGER" or ev_type == "TRAP_DISARMED":
				_spent_traps[ep] = true
		var tid := str(ev.get("target_id", ""))
		if not tid.is_empty() and _guardian_states.has(tid) and ev.get("target_hp") != null:
			_guardian_states[tid]["hp"] = int(ev["target_hp"])

	_current_idx = target_idx
	_scrubber.set_value_no_signal(float(target_idx))
	_step_lbl.text = "Event %d / %d" % [target_idx + 1, _events.size()]
	_play_btn.text = "Pause" if _playing else "Play"

	var cur_ev: Dictionary = _events[target_idx]
	_render_board(cur_ev, animate_fx)
	_highlight_chronicle(target_idx)


func _tile_center(pos: Vector2i) -> Vector2:
	var step := float(CELL_PX + GAP_PX)
	return Vector2(pos.x * step + CELL_PX * 0.5, pos.y * step + CELL_PX * 0.5)


func _render_board(cur_ev: Dictionary, animate_fx: bool) -> void:
	# Map guardian states by position
	var g_by_pos: Dictionary = {}
	for gid in _guardian_states.keys():
		var g: Dictionary = _guardian_states[gid]
		if int(g.get("hp", 0)) > 0:
			g_by_pos[Vector2i(int(g.get("x", 0)), int(g.get("y", 0)))] = g

	var core_pos := Vector2i(-1, -1)
	for kp in _grid_tiles.keys():
		if str(_grid_tiles[kp].get("type", "")) == "CORE":
			core_pos = kp
			break

	for y in GRID_H:
		for x in GRID_W:
			var pos := Vector2i(x, y)
			var tile: Dictionary = _grid_tiles.get(pos, {"type": "FLOOR", "entity_id": null})
			var w: Dictionary = _cell_nodes[pos]
			var panel: PanelContainer = w["panel"]
			var bg_tex: TextureRect = w["bg_tex"]
			var prop_tex: TextureRect = w["prop_tex"]
			var sig: OccultSigil = w["sigil"]
			var hp_bar: ProgressBar = w["hp_bar"]

			var tt := str(tile.get("type", "FLOOR"))
			var eid := str(tile.get("entity_id", ""))
			var bg := OccultTheme.BG_TILE
			var border := OccultTheme.BORDER_GOLD_DIM
			hp_bar.visible = false

			var near_core := core_pos.x >= 0 and absi(x - core_pos.x) <= 1 and absi(y - core_pos.y) <= 1
			bg_tex.texture = SpriteBank.tile("castle_dais_step" if near_core else ("castle_floor_0" if (x + y) % 2 == 0 else "castle_floor_1"))
			prop_tex.texture = null

			if g_by_pos.has(pos):
				var g: Dictionary = g_by_pos[pos]
				sig.visible = true
				var g_col := OccultTheme.CRIMSON_BRIGHT if str(g.get("tier", "")) == "boss" else OccultTheme.BORDER_GOLD
				sig.configure("guardian", eid, g_col)
				hp_bar.visible = true
				hp_bar.max_value = float(maxi(1, int(g.get("max_hp", 1))))
				hp_bar.value = float(int(g.get("hp", 0)))
			elif tt == "WALL":
				bg_tex.texture = SpriteBank.tile("castle_wall_battlement")
				sig.visible = false
				bg = OccultTheme.BG_WALL
			elif tt == "ENTRANCE":
				bg_tex.texture = SpriteBank.tile("castle_floor_0")
				prop_tex.texture = SpriteBank.tile("castle_gate")
				sig.visible = false
				border = OccultTheme.EMERALD
			elif tt == "CORE":
				bg_tex.texture = SpriteBank.tile("castle_dais_step")
				prop_tex.texture = SpriteBank.tile("castle_throne_dark")
				sig.visible = false
				border = OccultTheme.CRIMSON_BRIGHT
			elif tt == "TRAP":
				sig.visible = true
				sig.configure("trap", eid, OccultTheme.CRIMSON_BRIGHT, _spent_traps.has(pos))
			elif tt == "ARTIFACT":
				sig.visible = true
				sig.configure("artifact", eid, OccultTheme.AMBER)
			else:
				sig.visible = false

			panel.add_theme_stylebox_override("panel", OccultTheme.make_card_style(border, bg, 1, 2, 2))

	# Move raider token cleanly
	var step := float(CELL_PX + GAP_PX)
	var dest := Vector2(_raider_pos.x * step, _raider_pos.y * step)
	if animate_fx:
		if _raider_tween and _raider_tween.is_valid():
			_raider_tween.kill()
		_raider_tween = create_tween()
		_raider_tween.tween_property(_raider_token, "position", dest, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_raider_token.position = dest

	# Update Vitals
	var a_hp := int(cur_ev.get("attacker_hp", 0))
	var a_max := maxi(1, int(cur_ev.get("attacker_max_hp", 1)))
	_attacker_hp_lbl.text = "Raider HP: %d / %d" % [a_hp, a_max]
	_attacker_hp_bar.max_value = float(a_max)
	_attacker_hp_bar.value = float(a_hp)

	var c_hp := int(cur_ev.get("core_hp", 0))
	var c_max := maxi(1, int(cur_ev.get("core_max_hp", 1)))
	_core_hp_lbl.text = "Dungeon Core HP: %d / %d" % [c_hp, c_max]
	_core_hp_bar.max_value = float(c_max)
	_core_hp_bar.value = float(c_hp)

	var corr_score := int(cur_ev.get("corruption", 0))
	var corr_tier := str(cur_ev.get("corruption_tier", "STABLE"))
	_corr_lbl.text = "Sanctum Corruption: %d [%s]" % [corr_score, corr_tier]
	_corr_lbl.add_theme_color_override("font_color", OccultTheme.corruption_color(corr_tier))

	# Shader Corruption intensity & Game Feel Juice
	var mat := _vignette_rect.material as ShaderMaterial
	var base_intensity := clampf(float(corr_score) / 140.0 * 0.65, 0.0, 0.7)
	var ev_type := str(cur_ev.get("type", ""))
	if ev_type == "CORRUPTION_EVENT" or ev_type == "ARTIFACT_DRAWBACK":
		base_intensity = 0.95
	if mat:
		mat.set_shader_parameter("corruption_intensity", base_intensity)

	if animate_fx:
		_trigger_event_juice(cur_ev)


func _trigger_event_juice(ev: Dictionary) -> void:
	var ev_type := str(ev.get("type", ""))
	var dmg := int(ev.get("damage", 0))
	var heal := int(ev.get("heal", 0))
	var is_crit := bool(ev.get("is_crit", false))
	var pos_arr: Variant = ev.get("position", [_raider_pos.x, _raider_pos.y])
	var ev_pos := _raider_pos
	if pos_arr is Array and pos_arr.size() == 2:
		ev_pos = Vector2i(int(pos_arr[0]), int(pos_arr[1]))
	var px := _tile_center(ev_pos)

	if ev_type == "CORRUPTION_EVENT":
		_camera_juice.add_trauma(0.75)
		FloatingCombatText.spawn(_grid_holder, px, "ABYSSAL SURGE!", OccultTheme.CRIMSON_BRIGHT, true)
	elif ev_type == "TRAP_TRIGGER":
		_camera_juice.add_trauma(0.45)
		FloatingCombatText.spawn(_grid_holder, px, "-%d TRAP!" % dmg, OccultTheme.CRIMSON_BRIGHT, false)
	elif ev_type == "CORE_DAMAGE":
		_camera_juice.add_trauma(0.65 if is_crit else 0.4)
		FloatingCombatText.spawn(_grid_holder, px, "%s-%d CORE" % ["CRIT " if is_crit else "", dmg], OccultTheme.BORDER_GOLD_BRIGHT, is_crit)
	elif ev_type == "RAID_VICTORY":
		_camera_juice.add_trauma(0.95)
		FloatingCombatText.spawn(_grid_holder, px, "SANCTUM CONQUERED!", OccultTheme.BORDER_GOLD_BRIGHT, true)
	elif dmg > 0:
		_camera_juice.add_trauma(0.5 if is_crit else 0.25)
		var col := OccultTheme.CRIMSON_BRIGHT if str(ev.get("actor", "")) in ["DEFENDER", "STATUS", "CORRUPTION"] else OccultTheme.BORDER_GOLD_BRIGHT
		FloatingCombatText.spawn(_grid_holder, px, "%s-%d" % ["CRIT " if is_crit else "", dmg], col, is_crit)
	if heal > 0:
		FloatingCombatText.spawn(_grid_holder, px + Vector2(0, -14), "+%d" % heal, OccultTheme.EMERALD, false)


func _highlight_chronicle(idx: int) -> void:
	for i in _chronicle_rows.size():
		var lbl := _chronicle_rows[i]
		if i == idx:
			lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
		elif i < idx:
			lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
		else:
			lbl.add_theme_color_override("font_color", OccultTheme.TEXT_MUTED)
	if idx < _chronicle_rows.size():
		_chronicle_scroll.ensure_control_visible(_chronicle_rows[idx])

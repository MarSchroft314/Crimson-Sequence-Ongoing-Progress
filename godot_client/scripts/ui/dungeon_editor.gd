extends Control

signal back_to_map_requested

const GRID_W := 10
const GRID_H := 10

var _dungeon: Dictionary = {}
var _tiles_by_pos: Dictionary = {}  # Vector2i -> {x, y, type, entity_id}
var _cell_widgets: Dictionary = {}  # Vector2i -> Dictionary{panel, sigil, coord_lbl, bg_rect}
var _reachable_set: Dictionary = {}
var _shortest_path_set: Dictionary = {}

var _selected_tool_type: String = "WALL"
var _selected_entity_id: Variant = null
var _tool_buttons: Array[Dictionary] = []

var _title_lbl: Label
var _state_badge: Label
var _corr_lbl: Label
var _corr_bar: ProgressBar
var _caps_lbl: Label
var _hover_lbl: Label
var _error_banner: PanelContainer
var _error_lbl: Label
var _grid_container: GridContainer
var _palette_tabs: TabContainer
var _busy: bool = false


func _ready() -> void:
	_build_ui()
	GameState.open_editor_requested.connect(load_dungeon)
	if not GameState.editing_dungeon.is_empty():
		load_dungeon(GameState.editing_dungeon)


func _build_ui() -> void:
	var wmap_bg := TextureRect.new()
	wmap_bg.texture = SpriteBank.ui("bg_world_map_parchment")
	wmap_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	wmap_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wmap_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wmap_bg.modulate = Color(0.72, 0.69, 0.68, 1.0)
	wmap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wmap_bg)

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

	# Top Bar
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 12))
	root.add_child(top_card)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	top_card.add_child(top_hb)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(title_vb)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_vb.add_child(title_row)

	_title_lbl = Label.new()
	_title_lbl.text = "DUNGEON REBUILD EDITOR"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override("font_size", 17)
	_title_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	title_row.add_child(_title_lbl)

	_state_badge = Label.new()
	_state_badge.text = "REBUILDING"
	OccultTheme.style_badge(_state_badge, OccultTheme.INDIGO, Color(0.39, 0.4, 0.95, 0.16), OccultTheme.INDIGO)
	title_row.add_child(_state_badge)

	_caps_lbl = Label.new()
	_caps_lbl.text = "Left-click to paint · Right-click to clear"
	_caps_lbl.clip_text = true
	_caps_lbl.add_theme_font_size_override("font_size", 12)
	_caps_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	title_vb.add_child(_caps_lbl)

	# Corruption Vein Live Gauge
	var corr_vb := VBoxContainer.new()
	corr_vb.custom_minimum_size = Vector2(180, 0)
	top_hb.add_child(corr_vb)

	_corr_lbl = Label.new()
	_corr_lbl.text = "Corruption: 0 [STABLE]"
	_corr_lbl.add_theme_font_size_override("font_size", 12)
	corr_vb.add_child(_corr_lbl)

	_corr_bar = ProgressBar.new()
	_corr_bar.custom_minimum_size = Vector2(180, 12)
	_corr_bar.max_value = 140.0
	_corr_bar.show_percentage = false
	corr_vb.add_child(_corr_bar)

	# Action buttons
	var bfs_btn := Button.new()
	bfs_btn.text = "Check BFS"
	bfs_btn.pressed.connect(func() -> void:
		await _validate_only()
	)
	top_hb.add_child(bfs_btn)

	var save_btn := Button.new()
	save_btn.text = "Save Draft"
	OccultTheme.style_gold_button(save_btn)
	save_btn.pressed.connect(func() -> void:
		await _save_layout(false)
	)
	top_hb.add_child(save_btn)

	var fin_btn := Button.new()
	fin_btn.text = "Save & Finalize"
	OccultTheme.style_gold_button(fin_btn)
	fin_btn.pressed.connect(func() -> void:
		await _save_layout(true)
	)
	top_hb.add_child(fin_btn)

	var back_btn := Button.new()
	back_btn.text = "Map"
	back_btn.pressed.connect(func() -> void:
		back_to_map_requested.emit()
	)
	top_hb.add_child(back_btn)

	# Crimson Validation Error Banner
	_error_banner = PanelContainer.new()
	_error_banner.visible = false
	_error_banner.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.CRIMSON_BRIGHT, OccultTheme.CRIMSON_DARK, 2, 12))
	root.add_child(_error_banner)

	_error_lbl = Label.new()
	_error_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_lbl.add_theme_color_override("font_color", Color("#fecaca"))
	_error_banner.add_child(_error_lbl)

	# Main Split: Left 10x10 Grid | Right Categorized Palette
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)

	var grid_panel := PanelContainer.new()
	grid_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 14))
	body.add_child(grid_panel)

	var grid_vb := VBoxContainer.new()
	grid_vb.add_theme_constant_override("separation", 8)
	grid_panel.add_child(grid_vb)

	_grid_container = GridContainer.new()
	_grid_container.columns = GRID_W
	_grid_container.add_theme_constant_override("h_separation", 3)
	_grid_container.add_theme_constant_override("v_separation", 3)
	grid_vb.add_child(_grid_container)

	_build_empty_grid()

	_hover_lbl = Label.new()
	_hover_lbl.text = "Select a tool on the right and click any tile on the 10x10 grid."
	_hover_lbl.add_theme_font_size_override("font_size", 13)
	_hover_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	grid_vb.add_child(_hover_lbl)

	# Right Palette
	_palette_tabs = TabContainer.new()
	_palette_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_palette_tabs)


func _build_empty_grid() -> void:
	for y in GRID_H:
		for x in GRID_W:
			var pos := Vector2i(x, y)
			var cell := PanelContainer.new()
			cell.custom_minimum_size = Vector2(54, 54)
			cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			cell.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_TILE, 1, 2, 2))

			var overlay := Control.new()
			overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
			overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(overlay)

			var bg_tex := TextureRect.new()
			bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
			bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			bg_tex.stretch_mode = TextureRect.STRETCH_SCALE
			bg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			overlay.add_child(bg_tex)

			var ent_tex := TextureRect.new()
			ent_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
			ent_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ent_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ent_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ent_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			overlay.add_child(ent_tex)

			var coord_lbl := Label.new()
			coord_lbl.text = "%d,%d" % [x, y]
			coord_lbl.add_theme_font_size_override("font_size", 9)
			coord_lbl.add_theme_color_override("font_color", Color(0.6, 0.56, 0.5, 0.55))
			coord_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			overlay.add_child(coord_lbl)

			cell.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed:
					if ev.button_index == MOUSE_BUTTON_LEFT:
						_paint_tile(pos, _selected_tool_type, _selected_entity_id)
					elif ev.button_index == MOUSE_BUTTON_RIGHT:
						_paint_tile(pos, "FLOOR", null)
			)
			cell.mouse_entered.connect(func() -> void:
				_update_hover_info(pos)
			)
			_grid_container.add_child(cell)
			_cell_widgets[pos] = {"panel": cell, "bg_tex": bg_tex, "ent_tex": ent_tex, "coord_lbl": coord_lbl}


func load_dungeon(dungeon_detail: Dictionary) -> void:
	_dungeon = dungeon_detail.duplicate(true)
	_tiles_by_pos.clear()
	_reachable_set.clear()
	_shortest_path_set.clear()
	_error_banner.visible = false

	for y in GRID_H:
		for x in GRID_W:
			_tiles_by_pos[Vector2i(x, y)] = {"x": x, "y": y, "type": "FLOOR", "entity_id": null}

	var layout: Dictionary = _dungeon.get("layout_json", {})
	for t in layout.get("tiles", []):
		var p := Vector2i(int(t.get("x", 0)), int(t.get("y", 0)))
		_tiles_by_pos[p] = {
			"x": p.x,
			"y": p.y,
			"type": str(t.get("type", "FLOOR")),
			"entity_id": t.get("entity_id", null),
		}

	_title_lbl.text = "REBUILDING · %s" % str(_dungeon.get("name", "Sanctum"))
	var st := str(_dungeon.get("state", "REBUILDING"))
	_state_badge.text = st
	var sc := OccultTheme.state_color(st)
	OccultTheme.style_badge(_state_badge, sc, Color(sc.r, sc.g, sc.b, 0.16), sc)

	_rebuild_palette()
	_refresh_grid_visuals()
	_refresh_live_metrics()


func _rebuild_palette() -> void:
	for c in _palette_tabs.get_children():
		c.queue_free()
	_tool_buttons.clear()

	# Tab 1: Architecture
	var arch_box := _make_tab_vbox("Architecture")
	_add_tool_btn(arch_box, "Floor (Walkable Stone)", "FLOOR", null, "Clears tile to walkable dungeon stone.", OccultTheme.TEXT_ASH)
	_add_tool_btn(arch_box, "Wall (Stone Barrier)", "WALL", null, "Blocks movement; server BFS verifies Entrance->Core remains open.", OccultTheme.TEXT_PARCHMENT)
	_add_tool_btn(arch_box, "Entrance (Unique Spawn)", "ENTRANCE", null, "Moves the sole dungeon Entrance to clicked tile.", OccultTheme.EMERALD)
	_add_tool_btn(arch_box, "Castle Throne & Core (Unique Heart)", "CORE", null, "Moves the sole Castle Throne & Dungeon Core to clicked tile.", OccultTheme.CRIMSON_BRIGHT)

	# Split Guardians into 3 Tiers: Monsters (10), Powered Humans (4), Demigod Bosses (3)
	var mon_box := _make_tab_vbox("Monsters (10)")
	var hum_box := _make_tab_vbox("Powered Humans (4)")
	var demi_box := _make_tab_vbox("Demigod Bosses (3)")
	var guardians: Dictionary = GameState.rules.get("guardians", {})
	for gid in guardians.keys():
		var g: Dictionary = guardians[gid]
		var st: Dictionary = g.get("base_stats", {})
		var cat := str(g.get("category", "monster"))
		var p_id := str(g.get("pathway_id", ""))
		var p_tag := (" · " + GameState.pathway_name(p_id)) if not p_id.is_empty() else ""
		var label := "%s [%s · Cost %d%s] — HP %s / ATK %s / DEF %s" % [
			g.get("name", gid),
			str(g.get("tier", "")).to_upper(),
			int(g.get("placement_cost", 1)),
			p_tag,
			str(st.get("max_hp", 0)),
			str(st.get("atk", 0)),
			str(st.get("def", 0)),
		]
		var target_box := mon_box
		var col := OccultTheme.BORDER_GOLD
		if cat == "powered_human":
			target_box = hum_box
			col = OccultTheme.pathway_color(p_id) if not p_id.is_empty() else OccultTheme.EMERALD
		elif cat == "demigod" or str(g.get("tier", "")) == "demigod":
			target_box = demi_box
			col = OccultTheme.CRIMSON_BRIGHT
		elif str(g.get("tier", "")) == "boss":
			col = OccultTheme.CRIMSON_BRIGHT
		_add_tool_btn(target_box, label, "GUARDIAN", str(gid), str(g.get("lore", "")), col, "guardian", str(gid))

	# Tab 3: Traps (5)
	var trap_box := _make_tab_vbox("Traps (5)")
	var traps: Dictionary = GameState.rules.get("traps", {})
	for tid in traps.keys():
		var t: Dictionary = traps[tid]
		_add_tool_btn(trap_box, str(t.get("name", tid)), "TRAP", str(tid), str(t.get("lore", "")), OccultTheme.CRIMSON_BRIGHT, "trap", str(tid))

	# Tab 4: Sealed Artifacts (Owned + Socketed)
	var art_box := _make_tab_vbox("Sealed Artifacts")
	var owned_set: Dictionary = {}
	for aid in GameState.current_player.get("artifact_inventory", []):
		owned_set[str(aid)] = true
	for p in _tiles_by_pos.keys():
		var t: Dictionary = _tiles_by_pos[p]
		if str(t.get("type", "")) == "ARTIFACT" and t.get("entity_id") != null:
			owned_set[str(t.get("entity_id"))] = true

	var all_arts: Dictionary = GameState.rules.get("artifacts", {})
	for aid in owned_set.keys():
		if not all_arts.has(aid):
			continue
		var a: Dictionary = all_arts[aid]
		var title := "%s [Grade %d · +%d Corruption]" % [a.get("name", aid), int(a.get("grade", 3)), int(a.get("corruption_cost", 0))]
		var desc := "Buff: %s\nDrawback: %s" % [a.get("buff_summary", ""), a.get("drawback_summary", "")]
		_add_tool_btn(art_box, title, "ARTIFACT", str(aid), desc, OccultTheme.AMBER, "artifact", str(aid))

	_refresh_tool_highlights()


func _make_tab_vbox(tab_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_palette_tabs.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)
	return vb


func _add_tool_btn(
	parent: Control,
	title: String,
	t_type: String,
	entity_id: Variant,
	desc: String,
	col: Color,
	sig_kind: String = "",
	sig_id: String = ""
) -> void:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.text = "%s\n%s" % [title, desc] if not desc.is_empty() else title
	var icon_tex: Texture2D = null
	if sig_kind == "guardian" and not sig_id.is_empty():
		icon_tex = SpriteBank.monster(sig_id)
	elif sig_kind == "trap" and not sig_id.is_empty():
		icon_tex = SpriteBank.trap(sig_id)
	elif sig_kind == "artifact" and not sig_id.is_empty():
		icon_tex = SpriteBank.artifact(sig_id)
	elif t_type == "WALL":
		icon_tex = SpriteBank.tile("castle_wall_battlement")
	elif t_type == "FLOOR":
		icon_tex = SpriteBank.tile("castle_floor_0")
	elif t_type == "ENTRANCE":
		icon_tex = SpriteBank.tile("castle_gate")
	elif t_type == "CORE":
		icon_tex = SpriteBank.tile("castle_throne")
	if icon_tex != null:
		btn.icon = icon_tex
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 36)
	if not sig_kind.is_empty():
		btn.tooltip_text = desc
	btn.pressed.connect(func() -> void:
		_selected_tool_type = t_type
		_selected_entity_id = entity_id
		_refresh_tool_highlights()
	)
	parent.add_child(btn)
	_tool_buttons.append({"btn": btn, "type": t_type, "entity_id": entity_id, "color": col})


func _refresh_tool_highlights() -> void:
	for entry in _tool_buttons:
		var btn: Button = entry["btn"]
		var matches := (str(entry["type"]) == _selected_tool_type and str(entry["entity_id"]) == str(_selected_entity_id))
		var col: Color = entry["color"]
		if matches:
			btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(Color("#2a2216"), col, 2, 12, 8))
			btn.add_theme_color_override("font_color", Color("#f8e7bf"))
		else:
			btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(OccultTheme.BG_OBSIDIAN, OccultTheme.BORDER_GOLD_DIM, 1, 12, 8))
			btn.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)


func _paint_tile(pos: Vector2i, t_type: String, entity_id: Variant) -> void:
	_reachable_set.clear()
	_shortest_path_set.clear()
	_error_banner.visible = false

	# Keep Entrance and Core unique automatically while editing
	if t_type == "ENTRANCE" or t_type == "CORE":
		for p in _tiles_by_pos.keys():
			if str(_tiles_by_pos[p]["type"]) == t_type:
				_tiles_by_pos[p]["type"] = "FLOOR"
				_tiles_by_pos[p]["entity_id"] = null

	_tiles_by_pos[pos] = {
		"x": pos.x,
		"y": pos.y,
		"type": t_type,
		"entity_id": entity_id,
	}
	_refresh_grid_visuals()
	_refresh_live_metrics()
	_update_hover_info(pos)


func _refresh_grid_visuals() -> void:
	var core_pos := Vector2i(-1, -1)
	for kp in _tiles_by_pos.keys():
		if str(_tiles_by_pos[kp].get("type", "")) == "CORE":
			core_pos = kp
			break

	for y in GRID_H:
		for x in GRID_W:
			var pos := Vector2i(x, y)
			var tile: Dictionary = _tiles_by_pos[pos]
			var w: Dictionary = _cell_widgets[pos]
			var panel: PanelContainer = w["panel"]
			var bg_tex: TextureRect = w["bg_tex"]
			var ent_tex: TextureRect = w["ent_tex"]
			var t_type := str(tile.get("type", "FLOOR"))
			var eid := str(tile.get("entity_id", ""))

			var bg := OccultTheme.BG_TILE
			var border := OccultTheme.BORDER_GOLD_DIM
			if _shortest_path_set.has(pos):
				bg = Color("#16231d")
				border = OccultTheme.EMERALD
			elif not _reachable_set.is_empty() and not _reachable_set.has(pos) and t_type != "WALL":
				bg = Color("#2a1014")
				border = OccultTheme.CRIMSON_BRIGHT

			if core_pos.x >= 0 and absi(x - core_pos.x) <= 1 and absi(y - core_pos.y) <= 1:
				bg_tex.texture = SpriteBank.tile("castle_dais_step")
			elif core_pos.x >= 0 and x == core_pos.x and y < core_pos.y and absi(y - core_pos.y) <= 3:
				bg_tex.texture = SpriteBank.tile("castle_carpet_v")
			elif core_pos.x >= 0 and x == core_pos.x and y == core_pos.y + 2:
				bg_tex.texture = SpriteBank.tile("castle_carpet_v")
			else:
				bg_tex.texture = SpriteBank.tile("castle_floor_0" if (x + y) % 2 == 0 else "castle_floor_1")
			ent_tex.texture = null

			match t_type:
				"WALL":
					bg_tex.texture = SpriteBank.tile("castle_wall_battlement")
					bg = OccultTheme.BG_WALL
				"ENTRANCE":
					bg_tex.texture = SpriteBank.tile("castle_floor_0")
					ent_tex.texture = SpriteBank.tile("castle_gate")
					border = OccultTheme.EMERALD
				"CORE":
					bg_tex.texture = SpriteBank.tile("castle_dais_step")
					ent_tex.texture = SpriteBank.tile("castle_throne")
					border = OccultTheme.CRIMSON_BRIGHT
				"TRAP":
					bg_tex.texture = SpriteBank.tile("trap_plate")
					ent_tex.texture = SpriteBank.trap(eid)
				"GUARDIAN":
					ent_tex.texture = SpriteBank.monster(eid)
				"ARTIFACT":
					bg_tex.texture = SpriteBank.tile("artifact_pedestal")
					ent_tex.texture = SpriteBank.artifact(eid)
					border = OccultTheme.AMBER

			panel.add_theme_stylebox_override("panel", OccultTheme.make_card_style(border, bg, 1, 2, 2))


func _refresh_live_metrics() -> void:
	var traps := 0
	var guardians := 0
	var g_cost := 0
	var arts := 0
	var corr_score := 0

	var all_g: Dictionary = GameState.rules.get("guardians", {})
	var all_a: Dictionary = GameState.rules.get("artifacts", {})

	for pos in _tiles_by_pos.keys():
		var t: Dictionary = _tiles_by_pos[pos]
		var tt := str(t.get("type", "FLOOR"))
		var eid := str(t.get("entity_id", ""))
		if tt == "TRAP":
			traps += 1
		elif tt == "GUARDIAN":
			guardians += 1
			if all_g.has(eid):
				g_cost += int(all_g[eid].get("placement_cost", 1))
		elif tt == "ARTIFACT":
			arts += 1
			if all_a.has(eid):
				corr_score += int(all_a[eid].get("corruption_cost", 0))

	var tier_id := "STABLE"
	for tier in GameState.rules.get("corruption_tiers", []):
		if corr_score >= int(tier.get("min_score", 0)) and corr_score <= int(tier.get("max_score", 9999)):
			tier_id = str(tier.get("id", "STABLE"))
			break

	var caps: Dictionary = GameState.rules.get("placement_rules", {})
	_caps_lbl.text = "Guardians: %d/%d (Threat %d/%d)   |   Traps: %d/%d   |   Artifacts: %d/%d   |   Right-click erases" % [
		guardians,
		int(caps.get("max_guardians", 6)),
		g_cost,
		int(caps.get("max_guardian_cost", 12)),
		traps,
		int(caps.get("max_traps", 6)),
		arts,
		int(caps.get("max_artifacts", 3)),
	]

	var c_col := OccultTheme.corruption_color(tier_id)
	_corr_lbl.text = "Corruption: %d [%s]" % [corr_score, tier_id]
	_corr_lbl.add_theme_color_override("font_color", c_col)
	_corr_bar.value = float(clampi(corr_score, 0, 140))
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = c_col
	fill_sb.set_corner_radius_all(2)
	_corr_bar.add_theme_stylebox_override("fill", fill_sb)


func _update_hover_info(pos: Vector2i) -> void:
	var t: Dictionary = _tiles_by_pos.get(pos, {})
	var tt := str(t.get("type", "FLOOR"))
	var eid := str(t.get("entity_id", ""))
	if eid.is_empty() or t.get("entity_id") == null:
		_hover_lbl.text = "Tile (%d, %d): %s" % [pos.x, pos.y, tt]
	elif tt == "GUARDIAN":
		var g := GameState.guardian_info(eid)
		_hover_lbl.text = "Tile (%d, %d): Guardian %s (%s)" % [pos.x, pos.y, str(g.get("name", eid)), str(g.get("archetype", ""))]
	elif tt == "TRAP":
		var tr := GameState.trap_info(eid)
		_hover_lbl.text = "Tile (%d, %d): Trap %s — %s" % [pos.x, pos.y, str(tr.get("name", eid)), str(tr.get("lore", ""))]
	elif tt == "ARTIFACT":
		var a := GameState.artifact_info(eid)
		_hover_lbl.text = "Tile (%d, %d): %s — Buff: %s | Drawback: %s" % [
			pos.x, pos.y, str(a.get("name", eid)), str(a.get("buff_summary", "")), str(a.get("drawback_summary", ""))
		]


func collect_tiles_array() -> Array:
	var arr: Array = []
	for y in GRID_H:
		for x in GRID_W:
			arr.append(_tiles_by_pos[Vector2i(x, y)])
	return arr


func _handle_validation_error(res: Dictionary) -> void:
	var code := str(res.get("error_code", "INVALID"))
	var msg := str(res.get("error_message", "Invalid layout."))
	var details: Dictionary = res.get("error_details", {})
	_error_lbl.text = "[%s] %s" % [code, msg]
	_error_banner.visible = true

	_shortest_path_set.clear()
	_reachable_set.clear()
	if details.has("reachable_tiles") and details["reachable_tiles"] is Array:
		for pt in details["reachable_tiles"]:
			if pt is Array and pt.size() == 2:
				_reachable_set[Vector2i(int(pt[0]), int(pt[1]))] = true
	_refresh_grid_visuals()
	GameState.notify(msg, "error")


func _validate_only() -> Dictionary:
	if _busy or _dungeon.is_empty():
		return {}
	_busy = true
	var res := await ApiClient.validate_layout(str(_dungeon["id"]), collect_tiles_array())
	_busy = false
	if not res["ok"]:
		_handle_validation_error(res)
		return res
	_error_banner.visible = false
	_reachable_set.clear()
	_shortest_path_set.clear()
	var data: Dictionary = res["data"]
	for pt in data.get("shortest_path", []):
		if pt is Array and pt.size() == 2:
			_shortest_path_set[Vector2i(int(pt[0]), int(pt[1]))] = true
	_refresh_grid_visuals()
	GameState.notify(
		"BFS Path Verified! Shortest route: %d steps · Corruption %d [%s]." % [
			data.get("shortest_path", []).size(),
			int(data.get("corruption_score", 0)),
			str(data.get("corruption_tier", "STABLE")),
		],
		"success"
	)
	return res


func _save_layout(finalize: bool) -> Dictionary:
	if _busy or _dungeon.is_empty():
		return {}
	_busy = true
	var res := await ApiClient.save_layout(str(_dungeon["id"]), collect_tiles_array(), finalize)
	_busy = false
	if not res["ok"]:
		_handle_validation_error(res)
		return res
	var updated: Dictionary = res["data"]
	GameState.editing_dungeon = updated
	load_dungeon(updated)
	await GameState.load_dungeons()
	if finalize:
		GameState.notify("Sanctum saved & re-opened to PvP (PEACEFUL).", "success")
	else:
		GameState.notify("Sanctum layout saved (Revision v%d)." % int(updated.get("version", 1)), "success")
	return res

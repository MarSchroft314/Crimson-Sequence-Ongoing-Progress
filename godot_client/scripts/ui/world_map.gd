extends Control

var _equipped_consumables: Array[String] = []
var _consumable_box: HFlowContainer
var _rivals_grid: GridContainer
var _owned_grid: GridContainer
var _busy: bool = false


func _ready() -> void:
	_build_ui()
	GameState.dungeons_loaded.connect(_refresh)
	GameState.player_updated.connect(_refresh)
	GameState.rules_loaded.connect(_refresh)
	_refresh()


func _build_ui() -> void:
	var wmap_bg := TextureRect.new()
	wmap_bg.texture = SpriteBank.ui("bg_world_map_parchment")
	wmap_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	wmap_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wmap_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wmap_bg.modulate = Color(0.75, 0.72, 0.70, 1.0)
	wmap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wmap_bg)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 28)
	scroll.add_child(margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 18)
	margin.add_child(root)

	# Pre-Raid Consumable Loadout Bar
	var loadout_panel := PanelContainer.new()
	loadout_panel.add_theme_stylebox_override(
		"panel", OccultTheme.make_victorian_panel("velvet", 14)
	)
	root.add_child(loadout_panel)

	var loadout_vbox := VBoxContainer.new()
	loadout_vbox.add_theme_constant_override("separation", 8)
	loadout_panel.add_child(loadout_vbox)

	var loadout_top := HBoxContainer.new()
	loadout_vbox.add_child(loadout_top)
	var l_title := Label.new()
	l_title.text = "PRE-RAID RELIC LOADOUT (Equip up to 2 Consumables before Launching a Siege)"
	l_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_title.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	l_title.add_theme_font_size_override("font_size", 14)
	loadout_top.add_child(l_title)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh Map"
	refresh_btn.pressed.connect(func() -> void:
		await GameState.load_dungeons()
		await GameState.load_raids()
		await GameState.refresh_player()
	)
	loadout_top.add_child(refresh_btn)

	_consumable_box = HFlowContainer.new()
	_consumable_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_consumable_box.add_theme_constant_override("h_separation", 8)
	_consumable_box.add_theme_constant_override("v_separation", 8)
	loadout_vbox.add_child(_consumable_box)

	# Rival Sanctums
	var rivals_lbl := Label.new()
	rivals_lbl.text = "RIVAL SANCTUMS · CONQUEST TARGETS"
	rivals_lbl.add_theme_font_size_override("font_size", 18)
	rivals_lbl.add_theme_color_override("font_color", OccultTheme.CRIMSON_BRIGHT)
	root.add_child(rivals_lbl)

	_rivals_grid = GridContainer.new()
	_rivals_grid.columns = 2
	_rivals_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rivals_grid.add_theme_constant_override("h_separation", 16)
	_rivals_grid.add_theme_constant_override("v_separation", 16)
	root.add_child(_rivals_grid)

	# Owned / Conquered Sanctums
	var owned_lbl := Label.new()
	owned_lbl.text = "YOUR SANCTUMS · OWNED & CONQUERED CITADELS"
	owned_lbl.add_theme_font_size_override("font_size", 18)
	owned_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	root.add_child(owned_lbl)

	_owned_grid = GridContainer.new()
	_owned_grid.columns = 2
	_owned_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_owned_grid.add_theme_constant_override("h_separation", 16)
	_owned_grid.add_theme_constant_override("v_separation", 16)
	root.add_child(_owned_grid)


func _clear(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _refresh() -> void:
	if not is_inside_tree():
		return
	_refresh_consumables()
	_clear(_rivals_grid)
	_clear(_owned_grid)

	var my_id := str(GameState.current_player.get("id", ""))
	for d in GameState.dungeons:
		if not (d is Dictionary):
			continue
		var is_mine := str(d.get("owner_id", "")) == my_id
		var card := _build_dungeon_card(d, is_mine)
		if is_mine:
			_owned_grid.add_child(card)
		else:
			_rivals_grid.add_child(card)


func _refresh_consumables() -> void:
	_clear(_consumable_box)
	var inv: Dictionary = GameState.current_player.get("consumable_inventory", {})
	var valid_equipped: Array[String] = []
	for item_id in _equipped_consumables:
		if int(inv.get(item_id, 0)) > 0:
			valid_equipped.append(item_id)
	_equipped_consumables = valid_equipped

	var all_cons: Dictionary = GameState.rules.get("consumables", {})
	if all_cons.is_empty():
		return
	for item_id in all_cons.keys():
		var item: Dictionary = all_cons[item_id]
		var count := int(inv.get(item_id, 0))
		var is_eq := _equipped_consumables.has(str(item_id))
		var btn := Button.new()
		btn.icon = SpriteBank.potion(str(item_id))
		btn.disabled = count <= 0 and not is_eq
		btn.tooltip_text = "%s\n%s" % [item.get("lore", ""), item.get("description", "")]
		btn.text = "%s%s (x%d)" % [
			"[EQUIPPED] " if is_eq else "",
			str(item.get("name", item_id)),
			count,
		]
		if is_eq:
			OccultTheme.style_gold_button(btn)
		btn.pressed.connect(func() -> void:
			var id_s := str(item_id)
			if _equipped_consumables.has(id_s):
				_equipped_consumables.erase(id_s)
			else:
				if _equipped_consumables.size() >= 2:
					GameState.notify("You may equip at most 2 consumables per raid.", "warning")
					return
				_equipped_consumables.append(id_s)
			_refresh_consumables()
		)
		_consumable_box.add_child(btn)


func _build_dungeon_card(d: Dictionary, is_mine: bool) -> PanelContainer:
	var state_str := str(d.get("state", "PEACEFUL"))
	var corr_score := int(d.get("corruption_score", 0))
	var corr_tier := str(d.get("corruption_tier", "STABLE"))
	var border_col := OccultTheme.BORDER_GOLD if is_mine else OccultTheme.BORDER_GOLD_DIM
	if state_str == "OCCUPIED" and is_mine:
		border_col = OccultTheme.BORDER_GOLD_BRIGHT
	elif corr_tier == "ABYSSAL_BREACH":
		border_col = OccultTheme.CRIMSON_BRIGHT

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel_kind := "velvet" if corr_tier == "ABYSSAL_BREACH" else "gold"
	card.add_theme_stylebox_override(
		"panel", OccultTheme.make_victorian_panel(panel_kind, 16)
	)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	# Header row: Crest + Name + State Badge
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vb.add_child(hdr)

	var owner_uname := str(d.get("owner_username", "Unknown"))
	var rival_lore: Dictionary = GameState.rules.get("character_creation", {}).get("rival_lore", {})
	var p_id := str(d.get("owner_pathway_id", ""))
	if rival_lore.has(owner_uname):
		var pf := Control.new()
		pf.custom_minimum_size = Vector2(78, 78)
		pf.clip_contents = true
		var port := TextureRect.new()
		port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var panim := SpriteBank.portrait_anim(owner_uname)
		if panim != null and panim.get_width() >= 256:
			var atlas := AtlasTexture.new()
			atlas.atlas = panim
			atlas.region = Rect2(0, 0, panim.get_height(), panim.get_height())
			port.texture = atlas
		else:
			port.texture = SpriteBank.portrait(owner_uname)
		port.position = Vector2(8, 8)
		port.size = Vector2(62, 62)
		pf.add_child(port)
		var p_frame := TextureRect.new()
		p_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		p_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		p_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p_frame.texture = SpriteBank.ui("portrait_filigree_frame")
		p_frame.size = Vector2(78, 78)
		p_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pf.add_child(p_frame)
		hdr.add_child(pf)
	else:
		var sig := OccultSigil.new()
		sig.custom_minimum_size = Vector2(46, 46)
		sig.configure(
			"crest",
			str(d.get("owner_crest_id", "scarlet_eye")),
			OccultTheme.pathway_color(p_id)
		)
		hdr.add_child(sig)

	var tarot_icon := TextureRect.new()
	tarot_icon.texture = SpriteBank.tarot(p_id)
	tarot_icon.custom_minimum_size = Vector2(30, 40)
	tarot_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tarot_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tarot_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if tarot_icon.texture != null:
		hdr.add_child(tarot_icon)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(name_col)

	var d_name := Label.new()
	d_name.text = str(d.get("name", "Sanctum"))
	d_name.add_theme_font_size_override("font_size", 18)
	d_name.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	name_col.add_child(d_name)

	var seq_lvl := int(d.get("owner_sequence_level", 9))
	var owner_lbl := Label.new()
	owner_lbl.text = "%sMaster: %s · Seq %d (%s)" % [
		"[CONQUERED] " if is_mine and str(d.get("original_owner_id", "")) != str(d.get("owner_id", "")) else "",
		str(d.get("owner_username", "Unknown")),
		seq_lvl,
		GameState.sequence_title(p_id, seq_lvl),
	]
	owner_lbl.add_theme_font_size_override("font_size", 13)
	owner_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	name_col.add_child(owner_lbl)

	var state_badge := Label.new()
	state_badge.text = state_str
	state_badge.add_theme_font_size_override("font_size", 12)
	var s_col := OccultTheme.state_color(state_str)
	OccultTheme.style_badge(state_badge, s_col, Color(s_col.r, s_col.g, s_col.b, 0.14), s_col)
	hdr.add_child(state_badge)

	# Corruption Vein Meter
	var corr_row := HBoxContainer.new()
	corr_row.add_theme_constant_override("separation", 10)
	vb.add_child(corr_row)

	var c_lbl := Label.new()
	c_lbl.text = "Corruption: %d [%s]" % [corr_score, corr_tier]
	c_lbl.add_theme_font_size_override("font_size", 13)
	c_lbl.add_theme_color_override("font_color", OccultTheme.corruption_color(corr_tier))
	corr_row.add_child(c_lbl)

	var pb := ProgressBar.new()
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.custom_minimum_size = Vector2(0, 12)
	pb.max_value = 140.0
	pb.value = float(clampi(corr_score, 0, 140))
	pb.show_percentage = false
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = OccultTheme.corruption_color(corr_tier)
	fill_sb.set_corner_radius_all(2)
	pb.add_theme_stylebox_override("fill", fill_sb)
	corr_row.add_child(pb)

	# Composition Telemetry
	var stats_lbl := Label.new()
	stats_lbl.text = "Guardians: %d   |   Traps: %d   |   Sealed Artifacts: %d   |   Rev: v%d" % [
		int(d.get("guardian_count", 0)),
		int(d.get("trap_count", 0)),
		int(d.get("artifact_count", 0)),
		int(d.get("version", 1)),
	]
	stats_lbl.add_theme_font_size_override("font_size", 13)
	stats_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	vb.add_child(stats_lbl)

	if not is_mine:
		var tier_lbl := Label.new()
		var r_info: Dictionary = rival_lore.get(owner_uname, {})
		var demigod_title := str(r_info.get("title", "Demigod Sanctum Owner"))
		tier_lbl.text = "Defenders: Monsters (Tier 1) · Powered Humans (Tier 2) · Boss: %s (Tier 3)" % demigod_title
		tier_lbl.add_theme_font_size_override("font_size", 12)
		tier_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
		tier_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(tier_lbl)

	# Action Buttons
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	vb.add_child(actions)

	var did := str(d.get("id", ""))
	if not is_mine:
		var delve_btn := Button.new()
		delve_btn.text = "ENTER SOUL KNIGHT DELVE"
		delve_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		delve_btn.disabled = (state_str != "PEACEFUL") or _busy
		OccultTheme.style_crimson_cta_button(delve_btn)
		delve_btn.pressed.connect(func() -> void:
			await _on_launch_delve(did)
		)
		actions.add_child(delve_btn)

		var raid_btn := Button.new()
		raid_btn.text = "Quick Auto-Raid"
		raid_btn.disabled = (state_str != "PEACEFUL") or _busy
		OccultTheme.style_gold_button(raid_btn)
		raid_btn.pressed.connect(func() -> void:
			await _on_launch_raid(did)
		)
		actions.add_child(raid_btn)
	else:
		var rebuild_btn := Button.new()
		if state_str == "REBUILDING":
			rebuild_btn.text = "CONTINUE REBUILDING"
		elif state_str == "OCCUPIED":
			rebuild_btn.text = "REBUILD CONQUERED SANCTUM"
		else:
			rebuild_btn.text = "ENTER REBUILD MODE"
		rebuild_btn.disabled = (state_str == "UNDER_SIEGE") or _busy
		OccultTheme.style_gold_button(rebuild_btn)
		rebuild_btn.pressed.connect(func() -> void:
			await _on_enter_rebuild(did)
		)
		actions.add_child(rebuild_btn)

	# Replay Last Raid if exists
	var last_raid_id := _find_latest_raid_for(did)
	if not last_raid_id.is_empty():
		var replay_btn := Button.new()
		replay_btn.text = "View Last Replay"
		replay_btn.pressed.connect(func() -> void:
			await _on_open_replay(last_raid_id)
		)
		actions.add_child(replay_btn)

	return card


func _find_latest_raid_for(dungeon_id: String) -> String:
	for r in GameState.raids:
		if r is Dictionary and str(r.get("dungeon_id", "")) == dungeon_id:
			return str(r.get("id", ""))
	return ""


func _on_launch_delve(dungeon_id: String) -> void:
	if _busy:
		return
	_busy = true
	_refresh()
	var res := await ApiClient.start_interactive_raid(dungeon_id)
	_busy = false
	if not res["ok"]:
		GameState.notify(str(res["error_message"]), "error")
		await GameState.load_dungeons()
		return
	var session: Dictionary = res["data"]
	GameState.active_delve = session
	await GameState.load_dungeons()
	GameState.open_delve_requested.emit(session)


func _on_launch_raid(dungeon_id: String) -> void:
	if _busy:
		return
	_busy = true
	_refresh()
	GameState.notify("Siege initiated — resolving deterministic simulation...", "info")
	var res := await ApiClient.launch_raid(dungeon_id, _equipped_consumables)
	_busy = false
	if not res["ok"]:
		GameState.notify(str(res["error_message"]), "error")
		await GameState.load_dungeons()
		return

	var raid_detail: Dictionary = res["data"]
	GameState.active_raid = raid_detail
	await GameState.refresh_player()
	await GameState.load_dungeons()
	await GameState.load_raids()
	GameState.open_replay_requested.emit(raid_detail)


func _on_enter_rebuild(dungeon_id: String) -> void:
	if _busy:
		return
	_busy = true
	var res := await ApiClient.enter_rebuild(dungeon_id)
	_busy = false
	if not res["ok"]:
		GameState.notify(str(res["error_message"]), "error")
		return
	var detail: Dictionary = res["data"]
	GameState.editing_dungeon = detail
	await GameState.load_dungeons()
	GameState.open_editor_requested.emit(detail)


func _on_open_replay(raid_id: String) -> void:
	if _busy:
		return
	_busy = true
	var res := await ApiClient.fetch_raid(raid_id)
	_busy = false
	if not res["ok"]:
		GameState.notify(str(res["error_message"]), "error")
		return
	GameState.active_raid = res["data"]
	GameState.open_replay_requested.emit(res["data"])

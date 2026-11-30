extends PanelContainer

signal closed
signal open_advancement_requested
signal open_editor_requested
signal open_world_map_requested

var _npc_id: String = ""
var _npc: Dictionary = {}
var _portrait_rect: TextureRect
var _portrait_atlas: AtlasTexture
var _portrait_anim_sheet: Texture2D
var _portrait_frame_idx: int = 0
var _aura_timer: float = 0.0
var _blink_clock: float = 0.0
var _name_lbl: Label
var _title_lbl: Label
var _speech_lbl: RichTextLabel
var _choices_box: VBoxContainer
var _service_scroll: ScrollContainer
var _service_box: VBoxContainer
var _gold_lbl: Label
var _busy: bool = false
var _type_progress: float = 0.0
var _typing: bool = false
var _portrait_frame: Control
var _army_faction_filter: String = "ALL"


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(1040, 620)
	add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 16))
	_build_ui()
	GameState.player_updated.connect(_refresh_service_if_open)


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	# Victorian Banner Header
	var hdr_card := PanelContainer.new()
	hdr_card.add_theme_stylebox_override("panel", OccultTheme.make_header_banner_style(16, 8))
	root.add_child(hdr_card)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	hdr_card.add_child(hdr)

	var ribbon := PanelContainer.new()
	ribbon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ribbon.add_theme_stylebox_override("panel", OccultTheme.make_nameplate_style())
	hdr.add_child(ribbon)

	var id_vb := VBoxContainer.new()
	id_vb.add_theme_constant_override("separation", 1)
	ribbon.add_child(id_vb)

	_name_lbl = Label.new()
	_name_lbl.add_theme_font_size_override("font_size", 20)
	_name_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	id_vb.add_child(_name_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 12)
	_title_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	id_vb.add_child(_title_lbl)

	_gold_lbl = Label.new()
	_gold_lbl.add_theme_font_size_override("font_size", 16)
	_gold_lbl.add_theme_color_override("font_color", OccultTheme.AMBER)
	hdr.add_child(_gold_lbl)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	close_btn.pressed.connect(close_modal)
	hdr.add_child(close_btn)

	# Main Split: Left 128-Bit Animated NPC Dialogue & Choices | Right Interactive NPC Service / War Council
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	root.add_child(split)

	var left_card := PanelContainer.new()
	left_card.custom_minimum_size = Vector2(360, 0)
	left_card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("parchment", 14))
	split.add_child(left_card)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 10)
	left_card.add_child(left_vb)

	# 128-Bit Animated NPC Portrait Frame (4 animated expressions!)
	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vb.add_child(p_row)

	_portrait_frame = Control.new()
	_portrait_frame.custom_minimum_size = Vector2(174, 174)
	p_row.add_child(_portrait_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.position = Vector2(13, 13)
	_portrait_rect.size = Vector2(148, 148)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait_frame.add_child(_portrait_rect)

	var p_filigree := TextureRect.new()
	p_filigree.texture = SpriteBank.ui("portrait_filigree_frame")
	p_filigree.set_anchors_preset(Control.PRESET_FULL_RECT)
	p_filigree.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p_filigree.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_filigree.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p_filigree.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.add_child(p_filigree)

	_speech_lbl = RichTextLabel.new()
	_speech_lbl.bbcode_enabled = true
	_speech_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_speech_lbl.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and _typing:
			_typing = false
			_speech_lbl.visible_ratio = 1.0
	)
	left_vb.add_child(_speech_lbl)

	var q_hdr := Label.new()
	q_hdr.text = "INQUIRE (Triggers NPC Expression):"
	q_hdr.add_theme_font_size_override("font_size", 12)
	q_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
	left_vb.add_child(q_hdr)

	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 6)
	left_vb.add_child(_choices_box)

	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 14))
	split.add_child(right_card)

	_service_scroll = ScrollContainer.new()
	_service_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_card.add_child(_service_scroll)

	_service_box = VBoxContainer.new()
	_service_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_service_box.add_theme_constant_override("separation", 10)
	_service_scroll.add_child(_service_box)


func open_for_npc(npc_id: String) -> void:
	_npc_id = npc_id
	_npc = GameState.npc_info(npc_id)
	if _npc.is_empty():
		return

	_portrait_anim_sheet = SpriteBank.portrait_anim(npc_id)
	if _portrait_anim_sheet != null and _portrait_anim_sheet.get_width() >= 256:
		_portrait_atlas = AtlasTexture.new()
		_portrait_atlas.atlas = _portrait_anim_sheet
		_portrait_atlas.region = Rect2(0, 0, _portrait_anim_sheet.get_height(), _portrait_anim_sheet.get_height())
		_portrait_rect.texture = _portrait_atlas
	else:
		_portrait_atlas = null
		_portrait_rect.texture = SpriteBank.portrait(npc_id)
	_portrait_frame_idx = 0
	_aura_timer = 0.45

	_name_lbl.text = str(_npc.get("name", npc_id)).to_upper()
	_title_lbl.text = "%s  ·  %s" % [str(_npc.get("title", "")), str(_npc.get("station", ""))]
	_say_line("\"%s\"" % str(_npc.get("greeting", "")))

	for c in _choices_box.get_children():
		c.queue_free()
	for line in _npc.get("dialogue", []):
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 12)
		btn.text = str(line.get("prompt", "..."))
		var reply := str(line.get("reply", ""))
		btn.pressed.connect(func() -> void:
			_trigger_aura()
			_say_line("[color=#d8b467]> %s[/color]\n\n\"%s\"" % [btn.text, reply])
		)
		_choices_box.add_child(btn)

	var react_btn := Button.new()
	react_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	react_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	react_btn.add_theme_font_size_override("font_size", 12)
	react_btn.text = "How am I faring as a Sequence %d Beyonder?" % int(GameState.current_player.get("sequence_level", 9))
	react_btn.pressed.connect(func() -> void:
		_trigger_aura()
		_say_line("[color=#10b981]> %s[/color]\n\n\"%s\"" % [react_btn.text, _build_reactive_advice(npc_id)])
	)
	_choices_box.add_child(react_btn)

	_refresh_service_if_open()
	visible = true


func _trigger_aura() -> void:
	_aura_timer = 0.85
	_set_portrait_frame(3)


func _say_line(bbcode_text: String) -> void:
	_speech_lbl.text = bbcode_text
	_speech_lbl.visible_ratio = 0.0
	_type_progress = 0.0
	_typing = true


func _set_portrait_frame(idx: int) -> void:
	_portrait_frame_idx = clampi(idx, 0, 3)
	if _portrait_atlas != null and _portrait_anim_sheet != null:
		var fh := _portrait_anim_sheet.get_height()
		_portrait_atlas.region = Rect2(_portrait_frame_idx * fh, 0, fh, fh)


func _process(delta: float) -> void:
	if not visible:
		return
	_blink_clock += delta
	_aura_timer = maxf(0.0, _aura_timer - delta)

	if _typing:
		var text_len := maxf(16.0, float(_speech_lbl.get_total_character_count()))
		_type_progress += (delta * 96.0) / text_len
		if _type_progress >= 1.0:
			_speech_lbl.visible_ratio = 1.0
			_typing = false
		else:
			_speech_lbl.visible_ratio = _type_progress

	# Drive 128-bit 4-frame live portrait expressions (Idle=0, Speak=1, Blink=2, Mystical Aura=3)
	if _aura_timer > 0.0:
		_set_portrait_frame(3)
	elif _typing:
		_set_portrait_frame(1 if int(floor(_blink_clock * 7.5)) % 2 == 0 else 0)
	else:
		var cycle := fmod(_blink_clock, 3.2)
		_set_portrait_frame(2 if cycle > 2.94 else 0)


func _build_reactive_advice(npc_id: String) -> String:
	var p := GameState.current_player
	var pname := GameState.pathway_name(str(p.get("pathway_id", "crimson_vanguard")))
	var seq := int(p.get("sequence_level", 9))
	var echoes := GameState.gold()
	var squad := GameState.army_roster().size()
	var chars := int(p.get("characteristics_count", 0))
	match npc_id:
		"old_neil":
			return "You walk the %s path at Sequence %d with %d Characteristics. %s" % [pname, seq, chars, "Drink the advancement potion right away!" if chars >= 2 and seq > 7 else "Take Firebombs and Crimson Vitality Phials before facing Lord Vance."]
		"captain_dunn":
			return "You command %d of 4 allied units (%d Spirit Echoes in coffers). %s" % [squad, echoes, "Full War Council squad ready!" if squad >= 4 else "Recruit a Steam Bombardier or Spirit Medium to bolster your flank."]
		"madame_daly":
			return "Equipped steel shapes your Soul Knight strike: swap to the Nighthawk Revolver for rapid range-2 gunfire, or the Crimson Halberd for heavy cleaves."
		"miss_sharron":
			var unclaimed := maxi(0, GameState.rules.get("bounties", {}).size() - p.get("completed_bounties", []).size())
			return "%d Spirit World bounties still wait to be claimed. Dash ([Space]) through Demigod salvos inside a delve to return intact." % unclaimed
		_:
			return "Your %s Sequence %d presence steadies our Sanctum. Use %d Spirit Echoes wisely when fortifying conquered halls." % [pname, seq, echoes]


func close_modal() -> void:
	visible = false
	closed.emit()


func _refresh_service_if_open() -> void:
	if _npc.is_empty():
		return
	_gold_lbl.text = "Spirit Echoes: %d" % GameState.gold()
	for c in _service_box.get_children():
		c.queue_free()

	var service := str(_npc.get("service", ""))
	match service:
		"potion_shop":
			_render_potion_shop()
		"army_barracks":
			_render_army_barracks()
		"gear_shop":
			_render_gear_shop()
		"bounties":
			_render_bounties()
		"dungeon_editor":
			_render_architect_panel()
		"world_map", _:
			_render_world_cartographer()


func _render_potion_shop() -> void:
	var top := HBoxContainer.new()
	_service_box.add_child(top)
	var lbl := Label.new()
	lbl.text = "ALCHEMICAL POTIONS & SEQUENCE RITUAL"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	top.add_child(lbl)

	var adv_btn := Button.new()
	adv_btn.text = "Sequence Advancement Ritual"
	OccultTheme.style_gold_button(adv_btn)
	adv_btn.pressed.connect(func() -> void:
		close_modal()
		open_advancement_requested.emit()
	)
	top.add_child(adv_btn)

	var inv: Dictionary = GameState.current_player.get("consumable_inventory", {})
	var potions: Dictionary = GameState.rules.get("consumables", {})
	for pid in potions.keys():
		var p: Dictionary = potions[pid]
		var owned := int(inv.get(pid, 0))
		var price := int(p.get("price", 50))
		var row := _make_item_row(
			SpriteBank.potion(str(pid)),
			"%s (Owned: %d)" % [str(p.get("name", pid)), owned],
			"%s · Cost: %d Spirit Echoes" % [str(p.get("description", "")), price],
			"Buy 1 (%d)" % price,
			GameState.gold() >= price and not _busy,
			func() -> void:
				_busy = true
				var res := await ApiClient.buy_potion(str(pid), 1)
				_busy = false
				if res["ok"]:
					_trigger_aura()
					GameState.current_player = res["data"]["player"]
					GameState.player_updated.emit()
					GameState.notify("Purchased 1x %s." % str(p.get("name", pid)), "success")
				else:
					GameState.notify(str(res["error_message"]), "error")
		)
		_service_box.add_child(row)


func _render_army_barracks() -> void:
	var roster: Array = GameState.army_roster()
	var max_sz := int(GameState.rules.get("max_squad_size", 4))

	var squad_hdr := Label.new()
	squad_hdr.text = "WAR COUNCIL — CHOOSE YOUR ARMY (%d / %d DEPLOYED)" % [roster.size(), max_sz]
	squad_hdr.add_theme_font_size_override("font_size", 15)
	squad_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	_service_box.add_child(squad_hdr)

	var squad_hb := HBoxContainer.new()
	squad_hb.add_theme_constant_override("separation", 10)
	_service_box.add_child(squad_hb)
	for slot_idx in max_sz:
		var slot_vb := VBoxContainer.new()
		slot_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		slot_vb.add_theme_constant_override("separation", 4)
		squad_hb.add_child(slot_vb)

		var med := Control.new()
		med.custom_minimum_size = Vector2(92, 92)
		med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot_vb.add_child(med)

		if slot_idx < roster.size():
			var uid := str(roster[slot_idx])
			var u := GameState.army_unit_info(uid)
			var icon := TextureRect.new()
			icon.texture = SpriteBank.army(uid)
			icon.position = Vector2(18, 16)
			icon.size = Vector2(56, 56)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			med.add_child(icon)

			var ring := TextureRect.new()
			ring.texture = SpriteBank.ui("squad_slot_ring")
			ring.set_anchors_preset(Control.PRESET_FULL_RECT)
			ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ring.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			med.add_child(ring)

			var num_b := Label.new()
			num_b.text = "%d" % (slot_idx + 1)
			num_b.position = Vector2(36, 72)
			num_b.custom_minimum_size = Vector2(20, 18)
			num_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			num_b.add_theme_font_size_override("font_size", 11)
			num_b.add_theme_color_override("font_color", Color("#fef3c7"))
			med.add_child(num_b)

			var nl := Label.new()
			var slot_utype := str(u.get("unit_type", "human")).to_upper()
			nl.text = "%s [%s · %s]" % [str(u.get("name", uid)), slot_utype, str(u.get("role", "")).to_upper()]
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.add_theme_font_size_override("font_size", 10)
			nl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
			slot_vb.add_child(nl)

			var dis_btn := Button.new()
			dis_btn.add_theme_font_size_override("font_size", 10)
			dis_btn.text = "Dismiss"
			dis_btn.disabled = _busy
			var s_idx := slot_idx
			dis_btn.pressed.connect(func() -> void:
				_busy = true
				var res := await ApiClient.dismiss_unit(s_idx)
				_busy = false
				if res["ok"]:
					_trigger_aura()
					GameState.current_player = res["data"]["player"]
					GameState.player_updated.emit()
					GameState.notify("Unit dismissed from active squad.", "info")
				else:
					GameState.notify(str(res["error_message"]), "error")
			)
			slot_vb.add_child(dis_btn)
		else:
			var empty_ring := TextureRect.new()
			empty_ring.texture = SpriteBank.ui("squad_slot_add")
			empty_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
			empty_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			empty_ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			empty_ring.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			med.add_child(empty_ring)

			var elbl := Label.new()
			elbl.text = "Slot %d Open" % (slot_idx + 1)
			elbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			elbl.add_theme_font_size_override("font_size", 10)
			elbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
			slot_vb.add_child(elbl)

	var units: Dictionary = GameState.rules.get("army_units", {})
	var hum_cnt := 0
	var mon_cnt := 0
	for _uid in units.keys():
		if str(units[_uid].get("unit_type", "human")) == "monster":
			mon_cnt += 1
		else:
			hum_cnt += 1

	var f_bar := HFlowContainer.new()
	f_bar.add_theme_constant_override("h_separation", 6)
	f_bar.add_theme_constant_override("v_separation", 4)
	_service_box.add_child(f_bar)
	for fac in ["ALL", "HUMAN", "MONSTER", "Church Nighthawks", "Steam & Machinery Guild", "Sanguine & Spirit Order", "Shadow & Arcane Syndicate", "Bound Castle Monsters"]:
		var fb := Button.new()
		fb.add_theme_font_size_override("font_size", 11)
		if fac == "ALL":
			fb.text = "All Forces (%d)" % units.size()
		elif fac == "HUMAN":
			fb.text = "Human Soldiers (%d)" % hum_cnt
		elif fac == "MONSTER":
			fb.text = "Castle Monsters (%d)" % mon_cnt
		else:
			fb.text = fac
		if _army_faction_filter == fac:
			OccultTheme.style_gold_button(fb)
		var f_key: String = fac
		fb.pressed.connect(func() -> void:
			_army_faction_filter = f_key
			_refresh_service_if_open()
		)
		f_bar.add_child(fb)

	var units_grid := GridContainer.new()
	units_grid.columns = 3
	units_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	units_grid.add_theme_constant_override("h_separation", 10)
	units_grid.add_theme_constant_override("v_separation", 10)
	_service_box.add_child(units_grid)

	for uid in units.keys():
		var u: Dictionary = units[uid]
		var u_type := str(u.get("unit_type", "human"))
		if _army_faction_filter == "HUMAN" and u_type != "human":
			continue
		elif _army_faction_filter == "MONSTER" and u_type != "monster":
			continue
		elif not (_army_faction_filter in ["ALL", "HUMAN", "MONSTER"]) and str(u.get("faction", "")) != _army_faction_filter:
			continue
		var st: Dictionary = u.get("base_stats", {})
		var cost := int(u.get("recruit_cost", 80))
		var ab: Dictionary = u.get("ability", {})
		var card := _make_tarot_unit_card(
			SpriteBank.army(str(uid)),
			str(u.get("name", uid)),
			"[%s · %s]" % [u_type.to_upper(), str(u.get("role", "")).to_upper()],
			"%s · HP %s · ATK %s · DEF %s · Rng %d\n%s" % [
				str(u.get("faction", "")), str(st.get("max_hp", 0)), str(st.get("atk", 0)), str(st.get("def", 0)),
				int(u.get("attack_range", 1)), str(ab.get("name", "")),
			],
			"%dg · Recruit" % cost,
			roster.size() < max_sz and GameState.gold() >= cost and not _busy,
			func() -> void:
				_busy = true
				var res := await ApiClient.recruit_unit(str(uid))
				_busy = false
				if res["ok"]:
					_trigger_aura()
					GameState.current_player = res["data"]["player"]
					GameState.player_updated.emit()
					GameState.notify("Recruited %s into your squad!" % str(u.get("name", uid)), "success")
				else:
					GameState.notify(str(res["error_message"]), "error")
		)
		units_grid.add_child(card)


func _make_tarot_unit_card(
	icon_tex: Texture2D,
	title: String,
	role_txt: String,
	subtitle: String,
	btn_label: String,
	enabled: bool,
	on_press: Callable
) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", OccultTheme.make_unit_card_style(10))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	var tl := Label.new()
	tl.text = title
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	vb.add_child(tl)

	var rl := Label.new()
	rl.text = role_txt
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.add_theme_font_size_override("font_size", 10)
	rl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	vb.add_child(rl)

	var icon := TextureRect.new()
	icon.texture = icon_tex
	icon.custom_minimum_size = Vector2(62, 62)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(icon)

	var sl := Label.new()
	sl.text = subtitle
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.add_theme_font_size_override("font_size", 10)
	sl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	vb.add_child(sl)

	var btn := Button.new()
	btn.add_theme_font_size_override("font_size", 11)
	btn.text = btn_label
	btn.disabled = not enabled
	if enabled:
		OccultTheme.style_gold_button(btn)
	btn.pressed.connect(on_press)
	vb.add_child(btn)
	return pc


func _render_gear_shop() -> void:
	var hdr := Label.new()
	hdr.text = "GILDED ARMORY & OCCULT GEAR (8 Items)"
	hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	_service_box.add_child(hdr)

	var owned: Array = GameState.current_player.get("owned_gear", [])
	var eq: Dictionary = GameState.current_player.get("equipped_gear_json", {})
	var gear_map: Dictionary = GameState.rules.get("gear", {})
	for gid in gear_map.keys():
		var g: Dictionary = gear_map[gid]
		var slot := str(g.get("slot", "weapon"))
		var is_owned := owned.has(str(gid))
		var is_eq := str(eq.get(slot, "")) == str(gid)
		var price := int(g.get("price", 100))
		var btn_txt := "Equipped" if is_eq else ("Equip (%s)" % slot.capitalize() if is_owned else "Buy (%d)" % price)
		var can_act := (not is_eq and is_owned) or (not is_owned and GameState.gold() >= price)
		var row := _make_item_row(
			SpriteBank.gear(str(gid)),
			"%s [%s]" % [str(g.get("name", gid)), slot.to_upper()],
			"%s — %s" % [str(g.get("description", "")), str(g.get("lore", ""))],
			btn_txt,
			can_act and not _busy,
			func() -> void:
				_busy = true
				var res: Dictionary
				if is_owned:
					res = await ApiClient.equip_gear(slot, str(gid))
				else:
					res = await ApiClient.buy_gear(str(gid))
				_busy = false
				if res["ok"]:
					_trigger_aura()
					GameState.current_player = res["data"]["player"]
					GameState.player_updated.emit()
					GameState.notify("%s %s." % ["Equipped" if is_owned else "Purchased", str(g.get("name", gid))], "success")
				else:
					GameState.notify(str(res["error_message"]), "error")
		)
		_service_box.add_child(row)


func _render_bounties() -> void:
	var hdr := Label.new()
	hdr.text = "SPIRIT WORLD BOUNTY CONTRACTS (4)"
	hdr.add_theme_color_override("font_color", OccultTheme.VIOLET)
	_service_box.add_child(hdr)

	var claimed: Array = GameState.current_player.get("completed_bounties", [])
	var bounties: Dictionary = GameState.rules.get("bounties", {})
	for bid in bounties.keys():
		var b: Dictionary = bounties[bid]
		var is_claimed := claimed.has(str(bid))
		var rew_txt := "+%d Spirit Echoes" % int(b.get("reward_gold", 0))
		var pots: Dictionary = b.get("reward_potions", {})
		for pid in pots.keys():
			rew_txt += " · +%dx %s" % [int(pots[pid]), str(GameState.consumable_info(str(pid)).get("name", pid))]
		if b.get("reward_gear") != null:
			var gid := str(b["reward_gear"])
			rew_txt += " · Gear: %s" % str(GameState.gear_info(gid).get("name", gid))
		var row := _make_item_row(
			SpriteBank.artifact("bell_of_the_sunken_cathedral"),
			"%s%s" % ["[CLAIMED] " if is_claimed else "", str(b.get("name", bid))],
			"%s\nReward: %s" % [str(b.get("description", "")), rew_txt],
			"Claimed" if is_claimed else "Claim Reward",
			not is_claimed and not _busy,
			func() -> void:
				_busy = true
				var res := await ApiClient.claim_bounty(str(bid))
				_busy = false
				if res["ok"]:
					_trigger_aura()
					GameState.current_player = res["data"]["player"]
					GameState.player_updated.emit()
					GameState.notify("Claimed Bounty: %s!" % str(b.get("name", bid)), "success")
				else:
					GameState.notify(str(res["error_message"]), "warning")
		)
		_service_box.add_child(row)


func _render_architect_panel() -> void:
	var lbl := Label.new()
	lbl.text = "SANCTUM ARCHITECTURE & OWNED DUNGEONS\nManage your traps, walls, Monsters (10), Powered Humans (4), Demigod Bosses (3), and Sealed Artifacts with server BFS validation."
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_service_box.add_child(lbl)

	var btn := Button.new()
	btn.text = "Open My Sanctum in Dungeon Architect"
	OccultTheme.style_gold_button(btn)
	btn.pressed.connect(func() -> void:
		close_modal()
		open_editor_requested.emit()
	)
	_service_box.add_child(btn)


func _render_world_cartographer() -> void:
	var lbl := Label.new()
	lbl.text = "CARTOGRAPHY OF RIVAL DEMIGOD CITADELS\nLead your chosen Army Squad into a Soul Knight 2D Delve against Monsters, Powered Humans & Demigod Owners."
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_service_box.add_child(lbl)

	var btn := Button.new()
	btn.text = "Open World Conquest Map"
	OccultTheme.style_gold_button(btn)
	btn.pressed.connect(func() -> void:
		close_modal()
		open_world_map_requested.emit()
	)
	_service_box.add_child(btn)


func _make_item_row(
	icon_tex: Texture2D,
	title: String,
	subtitle: String,
	btn_label: String,
	enabled: bool,
	on_press: Callable
) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, OccultTheme.BG_ELEVATED, 1, 10))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	pc.add_child(hb)

	var icon := TextureRect.new()
	icon.texture = icon_tex
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hb.add_child(icon)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)

	var tl := Label.new()
	tl.text = title
	tl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	vb.add_child(tl)

	var sl := Label.new()
	sl.text = subtitle
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.add_theme_font_size_override("font_size", 12)
	sl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	vb.add_child(sl)

	var btn := Button.new()
	btn.text = btn_label
	btn.disabled = not enabled
	if enabled:
		OccultTheme.style_gold_button(btn)
	btn.pressed.connect(on_press)
	hb.add_child(btn)
	return pc

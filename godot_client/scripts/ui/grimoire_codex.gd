extends Control

var _tabs: TabContainer
var _subtitle_lbl: Label
var _theatre_hero: LayeredHeroSprite
var _theatre_astrolabe: Sprite2D
var _theatre_vfx_layer: Node2D
var _theatre_tarot: TextureRect
var _theatre_title_lbl: Label
var _theatre_lore_lbl: Label
var _theatre_btns_box: HFlowContainer
var _selected_pathway_id: String = ""
var _pathway_cards: Dictionary = {}
var _populated: bool = false
var _clock: float = 0.0


func _ready() -> void:
	_build_ui()
	GameState.rules_loaded.connect(_populate)
	visibility_changed.connect(_on_visibility_changed)
	if not GameState.rules.is_empty():
		_populate()


func _on_visibility_changed() -> void:
	if visible and not GameState.rules.is_empty():
		if not _populated:
			_populate()
		elif not _selected_pathway_id.is_empty():
			select_theatre_pathway(_selected_pathway_id, false)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	if _theatre_astrolabe != null:
		_theatre_astrolabe.rotation = _clock * 0.25


func _build_ui() -> void:
	var curtain_bg := TextureRect.new()
	curtain_bg.texture = SpriteBank.ui("bg_grimoire_curtain")
	curtain_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	curtain_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	curtain_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	curtain_bg.modulate = Color(0.62, 0.60, 0.66, 1.0)
	curtain_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(curtain_bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", OccultTheme.make_header_banner_style(16, 8))
	root.add_child(banner)

	var banner_vb := VBoxContainer.new()
	banner_vb.add_theme_constant_override("separation", 2)
	banner.add_child(banner_vb)

	var hdr := Label.new()
	hdr.text = "THE GRIMOIRE & BESTIARY · COMPLETE OCCULT COMPENDIUM"
	hdr.add_theme_font_size_override("font_size", 20)
	hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	banner_vb.add_child(hdr)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = "22 Sacred Pathways (Seq 9 -> 7 + Ultimates) · 17 Defenders (Monsters / Powered Humans / Demigods) · 8 Allied Armies"
	_subtitle_lbl.add_theme_font_size_override("font_size", 12)
	_subtitle_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	banner_vb.add_child(_subtitle_lbl)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)


func _clear_tabs() -> void:
	_pathway_cards.clear()
	_theatre_hero = null
	_theatre_astrolabe = null
	_theatre_vfx_layer = null
	_theatre_tarot = null
	_theatre_title_lbl = null
	_theatre_lore_lbl = null
	_theatre_btns_box = null
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()


func _populate() -> void:
	_clear_tabs()
	if GameState.rules.is_empty():
		return
	_populated = true

	var pathways: Dictionary = GameState.rules.get("pathways", {})
	var guardians: Dictionary = GameState.rules.get("guardians", {})
	var army_units: Dictionary = GameState.rules.get("army_units", {})
	var gear_cat: Dictionary = GameState.rules.get("gear", {})
	var cons: Dictionary = GameState.rules.get("consumables", {})
	var arts: Dictionary = GameState.rules.get("artifacts", {})
	var traps: Dictionary = GameState.rules.get("traps", {})
	var npcs: Dictionary = GameState.rules.get("npcs", {})
	var bounties: Dictionary = GameState.rules.get("bounties", {})

	var monster_ids: Array[String] = []
	var human_ids: Array[String] = []
	var demigod_ids: Array[String] = []
	for gid_v in guardians.keys():
		var gid := str(gid_v)
		var g: Dictionary = guardians[gid]
		var cat := str(g.get("category", "monster"))
		if cat == "powered_human":
			human_ids.append(gid)
		elif cat == "demigod" or str(g.get("tier", "")) == "demigod":
			demigod_ids.append(gid)
		else:
			monster_ids.append(gid)

	_subtitle_lbl.text = "%d Sacred Pathways · %d Monsters / %d Powered Humans / %d Demigods · %d Allied Armies · %d Artifacts · %d Traps · %d NPCs" % [
		pathways.size(), monster_ids.size(), human_ids.size(), demigod_ids.size(),
		army_units.size(), arts.size(), traps.size(), npcs.size()
	]

	# 1. Tab 1: 22 Pathways & Live Ability Theatre
	_build_pathways_theatre_tab(pathways)

	# 2. Tab 2: Monsters (10)
	var m_grid := _make_tab_grid("Monsters (%d)" % monster_ids.size(), 2)
	for gid in monster_ids:
		var g: Dictionary = guardians[gid]
		var st: Dictionary = g.get("base_stats", {})
		var meta := "Tier 1 Monster [%s] | Cost %d | HP %s | ATK %s | DEF %s" % [
			str(g.get("tier", "minion")).to_upper(), int(g.get("placement_cost", 1)),
			str(st.get("max_hp", 0)), str(st.get("atk", 0)), str(st.get("def", 0))
		]
		_add_codex_card(m_grid, SpriteBank.monster(gid), str(g.get("name", gid)), meta, str(g.get("lore", "")), OccultTheme.CRIMSON_BRIGHT, "gold")

	# 3. Tab 3: Powered Humans (4) & Demigods (3)
	var d_grid := _make_tab_grid("Beyonders (%d) & Demigods (%d)" % [human_ids.size(), demigod_ids.size()], 2)
	for gid in demigod_ids:
		var g: Dictionary = guardians[gid]
		var st: Dictionary = g.get("base_stats", {})
		var pid := str(g.get("pathway_id", ""))
		var p_txt := (" · " + GameState.pathway_name(pid)) if not pid.is_empty() else ""
		var meta := "TIER 3 DEMIGOD OWNER%s | HP %s | ATK %s | DEF %s" % [
			p_txt, str(st.get("max_hp", 0)), str(st.get("atk", 0)), str(st.get("def", 0))
		]
		_add_codex_card(d_grid, SpriteBank.monster(gid), str(g.get("name", gid)), meta, str(g.get("lore", "")), OccultTheme.BORDER_GOLD_BRIGHT, "crimson", Vector2(72, 72))
	for gid in human_ids:
		var g: Dictionary = guardians[gid]
		var st: Dictionary = g.get("base_stats", {})
		var pid := str(g.get("pathway_id", ""))
		var p_txt := (" · " + GameState.pathway_name(pid)) if not pid.is_empty() else ""
		var meta := "TIER 2 POWERED HUMAN%s | Cost %d | HP %s | ATK %s | DEF %s" % [
			p_txt, int(g.get("placement_cost", 3)),
			str(st.get("max_hp", 0)), str(st.get("atk", 0)), str(st.get("def", 0))
		]
		_add_codex_card(d_grid, SpriteBank.monster(gid), str(g.get("name", gid)), meta, str(g.get("lore", "")), OccultTheme.pathway_color(pid), "velvet")

	# 4. Tab 4: Allied Armies (8)
	var a_grid := _make_tab_grid("Allied Armies (%d)" % army_units.size(), 2)
	for uid_v in army_units.keys():
		var uid := str(uid_v)
		var u: Dictionary = army_units[uid]
		var st: Dictionary = u.get("base_stats", {})
		var fac := str(u.get("faction", "Nighthawks"))
		var ab_v: Variant = u.get("ability", {})
		var ab_dict: Dictionary = ab_v if ab_v is Dictionary else {}
		var ab_line := ("%s — %s" % [str(ab_dict.get("name", "")), str(ab_dict.get("description", ""))]) if not ab_dict.is_empty() else ""
		var u_type := str(u.get("unit_type", "human")).to_upper()
		var meta := "[%s] %s · Role: %s | Cost: %dg | HP %s | ATK %s | DEF %s" % [
			u_type, fac, str(u.get("role", "guard")).to_upper(), int(u.get("recruit_cost", 60)),
			str(st.get("max_hp", 0)), str(st.get("atk", 0)), str(st.get("def", 0))
		]
		var desc := "%s\nSpecial: %s" % [str(u.get("lore", "")), ab_line]
		_add_codex_card(a_grid, SpriteBank.army(uid), str(u.get("name", uid)), meta, desc, OccultTheme.EMERALD, "gold")

	# 5. Tab 5: Gear (8) & Potions (8)
	var gp_grid := _make_tab_grid("Gear (%d) & Potions (%d)" % [gear_cat.size(), cons.size()], 2)
	for gid_v in gear_cat.keys():
		var gid := str(gid_v)
		var it: Dictionary = gear_cat[gid]
		var meta := "GEAR [%s] | Price: %d Echoes" % [str(it.get("slot", "weapon")).to_upper(), int(it.get("price", 0))]
		var desc := "%s\n%s" % [str(it.get("description", "")), str(it.get("lore", ""))]
		_add_codex_card(gp_grid, SpriteBank.gear(gid), str(it.get("name", gid)), meta, desc.strip_edges(), OccultTheme.BORDER_GOLD, "velvet")
	for cid_v in cons.keys():
		var cid := str(cid_v)
		var it: Dictionary = cons[cid]
		var meta := "POTION | Price: %d Echoes | Trigger: %s" % [int(it.get("price", 0)), str(it.get("trigger", ""))]
		var desc := "%s\n%s" % [str(it.get("description", "")), str(it.get("lore", ""))]
		_add_codex_card(gp_grid, SpriteBank.potion(cid), str(it.get("name", cid)), meta, desc.strip_edges(), OccultTheme.INDIGO, "velvet")

	# 6. Tab 6: Artifacts (8) & Traps (5)
	var at_grid := _make_tab_grid("Artifacts (%d) & Traps (%d)" % [arts.size(), traps.size()], 2)
	for aid_v in arts.keys():
		var aid := str(aid_v)
		var a: Dictionary = arts[aid]
		var meta := "Grade %d Sealed Artifact | Corruption +%d" % [int(a.get("grade", 3)), int(a.get("corruption_cost", 0))]
		var desc := "Buff: %s\nDrawback: %s\n%s" % [a.get("buff_summary", ""), a.get("drawback_summary", ""), a.get("lore", "")]
		_add_codex_card(at_grid, SpriteBank.artifact(aid), str(a.get("name", aid)), meta, desc, OccultTheme.AMBER, "crimson")
	for tid_v in traps.keys():
		var tid := str(tid_v)
		var tr: Dictionary = traps[tid]
		var meta := "SANCTUM TRAP | Placement Cost: %d" % int(tr.get("placement_cost", 1))
		_add_codex_card(at_grid, SpriteBank.trap(tid), str(tr.get("name", tid)), meta, str(tr.get("lore", "")), OccultTheme.CRIMSON_BRIGHT, "velvet")

	# 7. Tab 7: Hub NPCs (6) & Bounties (4)
	var nb_grid := _make_tab_grid("Sanctum NPCs (%d) & Bounties (%d)" % [npcs.size(), bounties.size()], 2)
	for nid_v in npcs.keys():
		var nid := str(nid_v)
		var n: Dictionary = npcs[nid]
		var tex: Texture2D = SpriteBank.portrait_anim(nid)
		if tex != null and tex.get_width() >= 256:
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(0, 0, tex.get_height(), tex.get_height())
			tex = atlas
		var meta := "%s — %s" % [str(n.get("title", "Ally")), str(n.get("station", "Sanctum"))]
		var desc := "\"%s\"" % str(n.get("greeting", ""))
		_add_codex_card(nb_grid, tex, str(n.get("name", nid)), meta, desc, OccultTheme.BORDER_GOLD_BRIGHT, "gold", Vector2(68, 68))
	for bid_v in bounties.keys():
		var bid := str(bid_v)
		var b: Dictionary = bounties[bid]
		var meta := "BOUNTY CONTRACT | Reward: +%d Echoes" % int(b.get("reward_gold", 0))
		_add_codex_card(nb_grid, SpriteBank.ui("wax_seal_crimson"), str(b.get("name", bid)), meta, str(b.get("description", "")), OccultTheme.CRIMSON_BRIGHT, "crimson")


func _build_pathways_theatre_tab(pathways: Dictionary) -> void:
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 10)
	_tabs.add_child(outer)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "%d Pathways & Ability Theatre" % pathways.size())

	# Top Pinned Victorian Ability Theatre Stage
	var stage_panel := PanelContainer.new()
	stage_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 12))
	outer.add_child(stage_panel)

	var stage_hb := HBoxContainer.new()
	stage_hb.add_theme_constant_override("separation", 14)
	stage_panel.add_child(stage_hb)

	var vp_frame := PanelContainer.new()
	vp_frame.custom_minimum_size = Vector2(360, 186)
	vp_frame.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_DIM, Color("#0b090e"), 2, 4, 8))
	stage_hb.add_child(vp_frame)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_frame.add_child(svc)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svc.add_child(svp)

	var cam := Camera2D.new()
	cam.position = Vector2(180, 92)
	svp.add_child(cam)

	_theatre_astrolabe = Sprite2D.new()
	_theatre_astrolabe.texture = SpriteBank.ui("astrolabe_ring")
	_theatre_astrolabe.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_theatre_astrolabe.position = Vector2(180, 114)
	_theatre_astrolabe.scale = Vector2(0.84, 0.42)
	_theatre_astrolabe.modulate = Color(1.0, 0.9, 0.72, 0.78)
	svp.add_child(_theatre_astrolabe)

	var pedestal := Sprite2D.new()
	pedestal.texture = SpriteBank.ui("ritual_pedestal")
	pedestal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pedestal.position = Vector2(180, 126)
	pedestal.scale = Vector2(0.72, 0.72)
	pedestal.modulate = Color.WHITE
	svp.add_child(pedestal)

	_theatre_hero = LayeredHeroSprite.new()
	_theatre_hero.position = Vector2(180, 86)
	svp.add_child(_theatre_hero)

	_theatre_vfx_layer = Node2D.new()
	_theatre_vfx_layer.position = Vector2(180, 86)
	_theatre_vfx_layer.z_index = 22
	svp.add_child(_theatre_vfx_layer)

	# Stage Info + Test Cast Buttons
	var info_hb := HBoxContainer.new()
	info_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_hb.add_theme_constant_override("separation", 12)
	stage_hb.add_child(info_hb)

	_theatre_tarot = TextureRect.new()
	_theatre_tarot.custom_minimum_size = Vector2(78, 104)
	_theatre_tarot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_theatre_tarot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_theatre_tarot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	info_hb.add_child(_theatre_tarot)

	var details_vb := VBoxContainer.new()
	details_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details_vb.add_theme_constant_override("separation", 6)
	info_hb.add_child(details_vb)

	_theatre_title_lbl = Label.new()
	_theatre_title_lbl.add_theme_font_size_override("font_size", 18)
	_theatre_title_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	details_vb.add_child(_theatre_title_lbl)

	_theatre_lore_lbl = Label.new()
	_theatre_lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_theatre_lore_lbl.add_theme_font_size_override("font_size", 12)
	_theatre_lore_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	details_vb.add_child(_theatre_lore_lbl)

	_theatre_btns_box = HFlowContainer.new()
	_theatre_btns_box.add_theme_constant_override("h_separation", 6)
	_theatre_btns_box.add_theme_constant_override("v_separation", 6)
	details_vb.add_child(_theatre_btns_box)

	# Bottom Scrollable 22-Pathway Tarot Catalog Grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var p_grid := GridContainer.new()
	p_grid.columns = 2
	p_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_grid.add_theme_constant_override("h_separation", 10)
	p_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(p_grid)

	var first_pid := ""
	for pid_v in pathways.keys():
		var pid := str(pid_v)
		if first_pid.is_empty():
			first_pid = pid
		var p: Dictionary = pathways[pid]
		var col := OccultTheme.pathway_color(pid)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 10))
		p_grid.add_child(card)
		_pathway_cards[pid] = card

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var tarot_tr := TextureRect.new()
		tarot_tr.texture = SpriteBank.tarot(pid)
		tarot_tr.custom_minimum_size = Vector2(56, 74)
		tarot_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tarot_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tarot_tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hb.add_child(tarot_tr)

		var chibi_tr := TextureRect.new()
		chibi_tr.texture = SpriteBank.pathway_hero(pid)
		chibi_tr.custom_minimum_size = Vector2(52, 52)
		chibi_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		chibi_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chibi_tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hb.add_child(chibi_tr)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 3)
		hb.add_child(vb)

		var hdr_row := HBoxContainer.new()
		hdr_row.add_theme_constant_override("separation", 8)
		vb.add_child(hdr_row)

		var t_lbl := Label.new()
		t_lbl.text = "%s · %s — %s" % [str(p.get("tarot_numeral", "")), str(p.get("tarot_name", "")), str(p.get("name", pid))]
		t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t_lbl.add_theme_font_size_override("font_size", 14)
		t_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
		hdr_row.add_child(t_lbl)

		var grp_badge := Label.new()
		grp_badge.text = str(p.get("group", "Occult")).to_upper()
		grp_badge.add_theme_font_size_override("font_size", 10)
		OccultTheme.style_badge(grp_badge, col, Color(col.r, col.g, col.b, 0.14), OccultTheme.TEXT_PARCHMENT)
		hdr_row.add_child(grp_badge)

		var seqs: Dictionary = p.get("sequences", {})
		var ladder := Label.new()
		ladder.text = "Seq 9: %s  ->  Seq 8: %s  ->  Seq 7: %s" % [
			str(seqs.get("9", {}).get("title", "")),
			str(seqs.get("8", {}).get("title", "")),
			str(seqs.get("7", {}).get("title", "")),
		]
		ladder.add_theme_font_size_override("font_size", 12)
		ladder.add_theme_color_override("font_color", col)
		ladder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(ladder)

		var ult: Variant = p.get("ultimate_ability", {})
		var ult_name := str(ult.get("name", "")) if ult is Dictionary else ""
		var desc := Label.new()
		desc.text = "%s%s" % [str(p.get("summary", "")), ("  |  Ultimate: " + ult_name) if not ult_name.is_empty() else ""]
		desc.add_theme_font_size_override("font_size", 11)
		desc.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(desc)

		var p_btn := Button.new()
		p_btn.text = "Test in Theatre"
		p_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		OccultTheme.style_gold_button(p_btn)
		p_btn.pressed.connect(func() -> void:
			select_theatre_pathway(pid, true)
		)
		vb.add_child(p_btn)

	if not first_pid.is_empty():
		var cur_pid := str(GameState.current_player.get("pathway_id", ""))
		select_theatre_pathway(cur_pid if pathways.has(cur_pid) else first_pid, false)


func select_theatre_pathway(pid: String, cast_preview: bool = true) -> void:
	var pathways: Dictionary = GameState.rules.get("pathways", {})
	if not pathways.has(pid):
		return
	_selected_pathway_id = pid
	var p: Dictionary = pathways[pid]
	var col := OccultTheme.pathway_color(pid)

	for k_v in _pathway_cards.keys():
		var k := str(k_v)
		var c: PanelContainer = _pathway_cards[k]
		c.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold" if k == pid else "velvet", 10))

	if _theatre_hero != null:
		var app: Dictionary = {
			"hat": str(p.get("default_hat", "top_hat")),
			"coat": str(p.get("default_coat", "crimson")),
			"weapon": str(p.get("default_weapon", "silver_cane_sword")),
		}
		_theatre_hero.configure(pid, app, 1.45)
	if _theatre_astrolabe != null:
		_theatre_astrolabe.modulate = Color(col.r, col.g, col.b, 0.85)
	if _theatre_tarot != null:
		_theatre_tarot.texture = SpriteBank.tarot(pid)
	if _theatre_title_lbl != null:
		_theatre_title_lbl.text = "%s · %s — %s (%s Group)" % [
			str(p.get("tarot_numeral", "")), str(p.get("tarot_name", "")),
			str(p.get("name", pid)), str(p.get("group", "Occult"))
		]
	if _theatre_lore_lbl != null:
		var ult: Variant = p.get("ultimate_ability", {})
		var ult_desc := ("%s — %s" % [str(ult.get("name", "")), str(ult.get("description", ""))]) if ult is Dictionary else ""
		var dg_title := str(p.get("demigod_title", ""))
		var dg_prefix := ("[%s] " % dg_title) if not dg_title.is_empty() else ""
		_theatre_lore_lbl.text = "%s%s\nUltimate: %s" % [dg_prefix, str(p.get("summary", "")), ult_desc]

	if _theatre_btns_box != null:
		for ch in _theatre_btns_box.get_children():
			ch.queue_free()
		var slash_btn := Button.new()
		slash_btn.text = "Weapon Slash"
		slash_btn.pressed.connect(func() -> void:
			trigger_theatre_vfx("slash")
		)
		_theatre_btns_box.add_child(slash_btn)

		var seqs: Dictionary = p.get("sequences", {})
		for sk: String in ["9", "8", "7"]:
			var sd: Dictionary = seqs.get(sk, {})
			var ab_list: Array = sd.get("abilities", [])
			if ab_list.is_empty():
				continue
			var ab: Dictionary = ab_list[0]
			var vfx_spec: Dictionary = ab.get("vfx", {})
			var s_btn := Button.new()
			s_btn.text = "Seq %s: %s" % [sk, str(ab.get("name", "Skill"))]
			s_btn.tooltip_text = str(ab.get("description", ""))
			OccultTheme.style_gold_button(s_btn)
			s_btn.pressed.connect(func() -> void:
				_cast_theatre_spec(vfx_spec, str(ab.get("name", "Ability")), 0.72)
			)
			_theatre_btns_box.add_child(s_btn)

		var ult: Variant = p.get("ultimate_ability", {})
		if ult is Dictionary and not ult.is_empty():
			var u_btn := Button.new()
			u_btn.text = "Ultimate: %s" % str(ult.get("name", "Beyonder Burst"))
			u_btn.tooltip_text = str(ult.get("description", ""))
			OccultTheme.style_crimson_cta_button(u_btn)
			u_btn.pressed.connect(func() -> void:
				trigger_theatre_vfx("ultimate")
			)
			_theatre_btns_box.add_child(u_btn)

	if cast_preview:
		trigger_theatre_vfx("ultimate")


func trigger_theatre_vfx(tier_key: String) -> PathwayAbilityVfx:
	if _theatre_vfx_layer == null or _selected_pathway_id.is_empty():
		return null
	var pathways: Dictionary = GameState.rules.get("pathways", {})
	var p: Dictionary = pathways.get(_selected_pathway_id, {})
	if p.is_empty():
		return null
	var col := OccultTheme.pathway_color(_selected_pathway_id)
	if tier_key == "slash":
		if _theatre_hero != null:
			_theatre_hero.play_attack(Vector2.RIGHT)
		PixelVfx.spawn(_theatre_vfx_layer, "anime_slash_silver", 5, Vector2(18, 0), 0.0, 0.72, 20.0, 24, true, col)
		return null
	if tier_key == "ultimate":
		var ult: Variant = p.get("ultimate_ability", {})
		if ult is Dictionary:
			return _cast_theatre_spec(ult.get("vfx", {}), str(ult.get("name", "Ultimate")), 0.85)
	var sd: Dictionary = p.get("sequences", {}).get(tier_key, {})
	var abs_list: Array = sd.get("abilities", [])
	if not abs_list.is_empty():
		var ab: Dictionary = abs_list[0]
		return _cast_theatre_spec(ab.get("vfx", {}), str(ab.get("name", "Ability")), 0.72)
	return null


func _cast_theatre_spec(vfx_spec: Dictionary, label_txt: String, scl: float) -> PathwayAbilityVfx:
	if _theatre_vfx_layer == null:
		return null
	if _theatre_hero != null:
		_theatre_hero.play_attack(Vector2.RIGHT)
	FloatingCombatText.spawn(_theatre_vfx_layer, Vector2(0, -38), label_txt, OccultTheme.pathway_color(_selected_pathway_id), true)
	return PathwayAbilityVfx.spawn_ability(_theatre_vfx_layer, vfx_spec, Vector2.ZERO, Vector2.RIGHT, scl, 25)


func _make_tab_grid(tab_title: String, cols: int) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, tab_title)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(margin)

	var grid := GridContainer.new()
	grid.columns = cols
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	margin.add_child(grid)
	return grid


func _add_codex_card(
	parent: GridContainer,
	sprite_tex: Texture2D,
	title: String,
	meta: String,
	desc: String,
	accent: Color,
	panel_kind: String = "gold",
	icon_size: Vector2 = Vector2(56, 56)
) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel(panel_kind, 12))
	parent.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	card.add_child(hb)

	var icon_panel := PanelContainer.new()
	icon_panel.custom_minimum_size = icon_size + Vector2(10, 10)
	icon_panel.add_theme_stylebox_override("panel", OccultTheme.make_card_style(accent, OccultTheme.BG_OBSIDIAN, 1, 6, 4))
	hb.add_child(icon_panel)

	var tr := TextureRect.new()
	tr.texture = sprite_tex
	tr.custom_minimum_size = icon_size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_panel.add_child(tr)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	hb.add_child(vb)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 15)
	t_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	vb.add_child(t_lbl)

	if not meta.is_empty():
		var m_lbl := Label.new()
		m_lbl.text = meta
		m_lbl.add_theme_font_size_override("font_size", 11)
		m_lbl.add_theme_color_override("font_color", accent)
		m_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(m_lbl)

	var d_lbl := Label.new()
	d_lbl.text = desc
	d_lbl.add_theme_font_size_override("font_size", 12)
	d_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d_lbl)

extends Control

var _selected_crest: String = "scarlet_eye"
var _selected_pathway: String = "crimson_vanguard"
var _selected_origin: String = "nighthawk_defector"
var _selected_trait: String = "blood_oath"
var _selected_artifact: String = "clockwork_monocle"
var _selected_hat: String = "top_hat"
var _selected_coat: String = "crimson"
var _selected_weapon: String = "silver_cane_sword"
var _active_group: String = "ALL"

var _username_edit: LineEdit
var _password_edit: LineEdit
var _dungeon_edit: LineEdit
var _login_user_edit: LineEdit
var _login_pass_edit: LineEdit
var _status_label: Label

var _hero_preview: LayeredHeroSprite
var _preview_vfx_layer: Node2D
var _astrolabe_ring: Sprite2D
var _test_atk_btn: Button
var _skill_test_box: HFlowContainer

var _ladder_lbl: Label
var _stat_bars: Dictionary = {}
var _preview_label: RichTextLabel
var _sig_icon_rects: Array[TextureRect] = []

var _preset_box: HBoxContainer
var _group_bar: HFlowContainer
var _group_buttons: Dictionary = {}
var _pathway_grid: GridContainer
var _pathway_buttons: Dictionary = {}
var _crest_buttons: Dictionary = {}
var _origin_buttons: Dictionary = {}
var _trait_buttons: Dictionary = {}
var _artifact_buttons: Dictionary = {}
var _hat_buttons: Dictionary = {}
var _coat_buttons: Dictionary = {}
var _weapon_buttons: Dictionary = {}

var _crest_grid: HBoxContainer
var _origin_box: VBoxContainer
var _trait_box: VBoxContainer
var _artifact_box: VBoxContainer
var _hat_box: HBoxContainer
var _coat_box: HBoxContainer
var _weapon_box: HBoxContainer

var _demo_btn: Button
var _register_btn: Button
var _login_btn: Button
var _offline_banner: PanelContainer
var _reconnect_btn: Button
var _retry_timer: float = 0.0
var _reconnecting: bool = false


func _ready() -> void:
	_build_ui()
	GameState.rules_loaded.connect(_populate_rules)
	GameState.backend_status_changed.connect(_on_backend_status_changed)
	if GameState.rules.is_empty():
		_reconnecting = true
		await GameState.load_rules()
		if not is_inside_tree():
			return
		_reconnecting = false
	else:
		_populate_rules()
	_on_backend_status_changed(GameState.backend_online)


func _process(delta: float) -> void:
	if visible and _astrolabe_ring != null:
		_astrolabe_ring.rotation += delta * 0.28
	if visible and not GameState.backend_online and not _reconnecting:
		_retry_timer += delta
		if _retry_timer >= 3.5:
			_retry_timer = 0.0
			_on_reconnect_pressed()


func _build_ui() -> void:
	var bg_fallback := ColorRect.new()
	bg_fallback.color = OccultTheme.BG_OBSIDIAN
	bg_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_fallback)

	var curtain_bg := TextureRect.new()
	curtain_bg.texture = SpriteBank.ui("bg_grimoire_curtain")
	curtain_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	curtain_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	curtain_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	curtain_bg.modulate = Color(0.80, 0.78, 0.82, 1.0)
	curtain_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(curtain_bg)

	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 20)
	outer.add_theme_constant_override("margin_right", 20)
	outer.add_theme_constant_override("margin_top", 14)
	outer.add_theme_constant_override("margin_bottom", 14)
	add_child(outer)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 10)
	outer.add_child(root_vbox)

	# Ornate Victorian Header Banner + Quick Demo Login
	var hero_panel := PanelContainer.new()
	hero_panel.add_theme_stylebox_override("panel", OccultTheme.make_header_banner_style(22, 10))
	root_vbox.add_child(hero_panel)

	var hero_hbox := HBoxContainer.new()
	hero_hbox.add_theme_constant_override("separation", 14)
	hero_panel.add_child(hero_hbox)

	var seal_icon := TextureRect.new()
	seal_icon.texture = SpriteBank.ui("wax_seal_crimson")
	seal_icon.custom_minimum_size = Vector2(54, 54)
	seal_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hero_hbox.add_child(seal_icon)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 2)
	hero_hbox.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "CRIMSON SEQUENCE  —  CHOSEN OF THE PATHWAY"
	title_lbl.add_theme_font_size_override("font_size", 25)
	title_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	title_vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "22 Occult Pathways · Bespoke 2D Anime Abilities · Selectable Allied Armies · 128-Bit Animated Sanctum NPCs"
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	title_vbox.add_child(sub_lbl)

	_preset_box = HBoxContainer.new()
	_preset_box.add_theme_constant_override("separation", 6)
	title_vbox.add_child(_preset_box)

	_demo_btn = Button.new()
	_demo_btn.name = "DemoLoginButton"
	_demo_btn.text = "DEMO LOGIN · Klein Moretti"
	_demo_btn.custom_minimum_size = Vector2(250, 44)
	OccultTheme.style_crimson_cta_button(_demo_btn)
	_demo_btn.pressed.connect(_on_demo_login_pressed)
	hero_hbox.add_child(_demo_btn)

	_offline_banner = PanelContainer.new()
	_offline_banner.visible = false
	_offline_banner.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.AMBER, Color("#24180c"), 2, 10, 6))
	root_vbox.add_child(_offline_banner)

	var off_hb := HBoxContainer.new()
	off_hb.add_theme_constant_override("separation", 12)
	_offline_banner.add_child(off_hb)

	var off_lbl := Label.new()
	off_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	off_lbl.text = "Backend offline (http://127.0.0.1:8000) — Previewing all 22 Pathways locally. Run play.ps1 to start server & log in."
	off_lbl.add_theme_font_size_override("font_size", 12)
	off_lbl.add_theme_color_override("font_color", Color("#fde68a"))
	off_hb.add_child(off_lbl)

	_reconnect_btn = Button.new()
	_reconnect_btn.text = "Reconnect Backend"
	_reconnect_btn.add_theme_font_size_override("font_size", 12)
	OccultTheme.style_gold_button(_reconnect_btn)
	_reconnect_btn.pressed.connect(_on_reconnect_pressed)
	off_hb.add_child(_reconnect_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.visible = false
	_status_label.add_theme_color_override("font_color", OccultTheme.CRIMSON_BRIGHT)
	root_vbox.add_child(_status_label)

	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(tabs)

	# TAB 1: Victorian 3-Column Pathways & Character Creation Grimoire
	var forge_tab := HBoxContainer.new()
	forge_tab.name = "Pathways & Character Creation Grimoire (22 Pathways)"
	forge_tab.add_theme_constant_override("separation", 14)
	tabs.add_child(forge_tab)

	# LEFT COLUMN: 22 Occult Pathways Tarot Selector
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(445, 0)
	left_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 12))
	forge_tab.add_child(left_panel)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vb)

	var p_hdr := Label.new()
	p_hdr.text = "I. SELECT OCCULT PATHWAY (22 TAROT ARCANAS)"
	p_hdr.add_theme_font_size_override("font_size", 14)
	p_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	left_vb.add_child(p_hdr)

	_group_bar = HFlowContainer.new()
	_group_bar.add_theme_constant_override("h_separation", 5)
	_group_bar.add_theme_constant_override("v_separation", 5)
	left_vb.add_child(_group_bar)

	var path_scroll := ScrollContainer.new()
	path_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	path_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vb.add_child(path_scroll)

	_pathway_grid = GridContainer.new()
	_pathway_grid.columns = 3
	_pathway_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pathway_grid.add_theme_constant_override("h_separation", 8)
	_pathway_grid.add_theme_constant_override("v_separation", 8)
	path_scroll.add_child(_pathway_grid)

	# CENTER COLUMN: Velvet Astrolabe Pedestal, Anime Skill Preview, Appearance & Identity
	var center_panel := PanelContainer.new()
	center_panel.custom_minimum_size = Vector2(430, 0)
	center_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 12))
	forge_tab.add_child(center_panel)

	var center_scroll := ScrollContainer.new()
	center_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center_panel.add_child(center_scroll)

	var center_vb := VBoxContainer.new()
	center_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vb.add_theme_constant_override("separation", 8)
	center_scroll.add_child(center_vb)

	var stage_hdr := Label.new()
	stage_hdr.text = "II. BEYONDER RITUAL PEDESTAL & ABILITY ANIMATIONS"
	stage_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_hdr.add_theme_font_size_override("font_size", 13)
	stage_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	center_vb.add_child(stage_hdr)

	var prev_frame := PanelContainer.new()
	prev_frame.custom_minimum_size = Vector2(0, 210)
	prev_frame.add_theme_stylebox_override("panel", OccultTheme.make_hud_glass_style(OccultTheme.BORDER_GOLD, 4, 8))
	center_vb.add_child(prev_frame)

	var svc := SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	prev_frame.add_child(svc)

	var svp := SubViewport.new()
	svp.transparent_bg = true
	svc.add_child(svp)

	var cam := Camera2D.new()
	cam.position = Vector2(200, 102)
	svp.add_child(cam)

	_astrolabe_ring = Sprite2D.new()
	_astrolabe_ring.texture = SpriteBank.ui("astrolabe_ring")
	_astrolabe_ring.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_astrolabe_ring.position = Vector2(200, 126)
	_astrolabe_ring.scale = Vector2(0.76, 0.34)
	_astrolabe_ring.modulate = Color(1.0, 0.9, 0.72, 0.65)
	svp.add_child(_astrolabe_ring)

	var ped_sprite := Sprite2D.new()
	ped_sprite.texture = SpriteBank.ui("ritual_pedestal")
	ped_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ped_sprite.position = Vector2(200, 144)
	ped_sprite.scale = Vector2(0.78, 0.78)
	svp.add_child(ped_sprite)

	_hero_preview = LayeredHeroSprite.new()
	_hero_preview.position = Vector2(200, 92)
	svp.add_child(_hero_preview)

	_preview_vfx_layer = Node2D.new()
	_preview_vfx_layer.position = Vector2(200, 96)
	_preview_vfx_layer.z_index = 18
	svp.add_child(_preview_vfx_layer)

	_skill_test_box = HFlowContainer.new()
	_skill_test_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_skill_test_box.add_theme_constant_override("h_separation", 6)
	_skill_test_box.add_theme_constant_override("v_separation", 5)
	center_vb.add_child(_skill_test_box)

	var fields_grid := GridContainer.new()
	fields_grid.columns = 2
	fields_grid.add_theme_constant_override("h_separation", 8)
	fields_grid.add_theme_constant_override("v_separation", 4)
	center_vb.add_child(fields_grid)
	_username_edit = _add_grid_field(fields_grid, "Beyonder Alias", "e.g. audrey_hall")
	_dungeon_edit = _add_grid_field(fields_grid, "Sanctum Name", "e.g. Gilded Manor Sanctum")
	_password_edit = _add_grid_field(fields_grid, "Passphrase", "minimum 4 characters", true)

	var cust_lbl := Label.new()
	cust_lbl.text = "Appearance & Starter Arsenal"
	cust_lbl.add_theme_font_size_override("font_size", 12)
	cust_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
	center_vb.add_child(cust_lbl)

	_hat_box = HBoxContainer.new()
	_hat_box.add_theme_constant_override("separation", 4)
	center_vb.add_child(_hat_box)
	_coat_box = HBoxContainer.new()
	_coat_box.add_theme_constant_override("separation", 4)
	center_vb.add_child(_coat_box)
	_weapon_box = HBoxContainer.new()
	_weapon_box.add_theme_constant_override("separation", 4)
	center_vb.add_child(_weapon_box)

	var cr_lbl := Label.new()
	cr_lbl.text = "House Crest"
	cr_lbl.add_theme_font_size_override("font_size", 12)
	cr_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
	center_vb.add_child(cr_lbl)

	_crest_grid = HBoxContainer.new()
	_crest_grid.add_theme_constant_override("separation", 6)
	center_vb.add_child(_crest_grid)

	# RIGHT COLUMN: Dark Parchment Grimoire Ledger + Stat Gauges + Traits/Origin/Artifact + BEGIN CONQUEST
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("parchment", 12))
	forge_tab.add_child(right_panel)

	var right_outer_vb := VBoxContainer.new()
	right_outer_vb.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_outer_vb)

	var r_hdr := Label.new()
	r_hdr.text = "III. PATHWAY LEDGER, SEQUENCE LADDER & OATHS"
	r_hdr.add_theme_font_size_override("font_size", 14)
	r_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	right_outer_vb.add_child(r_hdr)

	_ladder_lbl = Label.new()
	_ladder_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ladder_lbl.add_theme_font_size_override("font_size", 13)
	_ladder_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	right_outer_vb.add_child(_ladder_lbl)

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 4)
	right_outer_vb.add_child(stats_box)
	for stat_key in [["max_hp", "Vitality (HP)", OccultTheme.EMERALD, 210.0], ["atk", "Occult Power", OccultTheme.CRIMSON_BRIGHT, 36.0], ["def", "Ward Defense", OccultTheme.BORDER_GOLD_BRIGHT, 16.0], ["speed", "Agility Speed", Color("#38bdf8"), 145.0]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		stats_box.add_child(row)
		var sl := Label.new()
		sl.text = stat_key[1]
		sl.custom_minimum_size = Vector2(96, 0)
		sl.add_theme_font_size_override("font_size", 12)
		sl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
		row.add_child(sl)
		var bar := _make_stat_bar(stat_key[2], stat_key[3])
		row.add_child(bar)
		var vl := Label.new()
		vl.custom_minimum_size = Vector2(36, 0)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.add_theme_font_size_override("font_size", 12)
		row.add_child(vl)
		_stat_bars[stat_key[0]] = {"bar": bar, "lbl": vl}

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_outer_vb.add_child(right_scroll)

	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", 6)
	right_scroll.add_child(right_vb)

	_preview_label = RichTextLabel.new()
	_preview_label.bbcode_enabled = true
	_preview_label.fit_content = true
	right_vb.add_child(_preview_label)

	var o_lbl := Label.new()
	o_lbl.text = "Background Origin"
	o_lbl.add_theme_font_size_override("font_size", 13)
	o_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
	right_vb.add_child(o_lbl)
	_origin_box = VBoxContainer.new()
	_origin_box.add_theme_constant_override("separation", 4)
	right_vb.add_child(_origin_box)

	var t_lbl := Label.new()
	t_lbl.text = "Innate Occult Trait"
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD)
	right_vb.add_child(t_lbl)
	_trait_box = VBoxContainer.new()
	_trait_box.add_theme_constant_override("separation", 4)
	right_vb.add_child(_trait_box)

	var a_lbl := Label.new()
	a_lbl.text = "Starter Sealed Artifact (Buff + Drawback)"
	a_lbl.add_theme_font_size_override("font_size", 13)
	a_lbl.add_theme_color_override("font_color", OccultTheme.AMBER)
	right_vb.add_child(a_lbl)
	_artifact_box = VBoxContainer.new()
	_artifact_box.add_theme_constant_override("separation", 4)
	right_vb.add_child(_artifact_box)

	var sig_row := HBoxContainer.new()
	sig_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sig_row.add_theme_constant_override("separation", 10)
	right_outer_vb.add_child(sig_row)
	_sig_icon_rects.clear()
	for icon_id: String in ["icon_ability_mirror", "icon_ability_sword", "icon_ability_marionette"]:
		var fr := PanelContainer.new()
		fr.add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD, OccultTheme.BG_OBSIDIAN, 2, 3, 4))
		var tr := TextureRect.new()
		tr.texture = SpriteBank.ui(icon_id)
		tr.custom_minimum_size = Vector2(38, 38)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fr.add_child(tr)
		sig_row.add_child(fr)
		_sig_icon_rects.append(tr)

	_register_btn = Button.new()
	_register_btn.icon = SpriteBank.ui("wax_seal_crimson")
	_register_btn.expand_icon = true
	_register_btn.add_theme_constant_override("icon_max_width", 28)
	_register_btn.text = "BEGIN CONQUEST — ENTER SANCTUM HUB"
	_register_btn.custom_minimum_size = Vector2(0, 48)
	OccultTheme.style_crimson_cta_button(_register_btn)
	_register_btn.pressed.connect(_on_register_pressed)
	right_outer_vb.add_child(_register_btn)

	# TAB 2: Returning Login
	var login_tab := CenterContainer.new()
	login_tab.name = "Returning Login"
	tabs.add_child(login_tab)

	var login_card := PanelContainer.new()
	login_card.custom_minimum_size = Vector2(460, 0)
	login_card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 26))
	login_tab.add_child(login_card)

	var login_vbox := VBoxContainer.new()
	login_vbox.add_theme_constant_override("separation", 12)
	login_card.add_child(login_vbox)

	var login_hdr := Label.new()
	login_hdr.text = "UNSEAL EXISTING SANCTUM"
	login_hdr.add_theme_font_size_override("font_size", 20)
	login_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	login_vbox.add_child(login_hdr)

	_login_user_edit = _add_grid_field(login_vbox, "Username", "klein_moretti")
	_login_pass_edit = _add_grid_field(login_vbox, "Passphrase", "password", true)

	_login_btn = Button.new()
	_login_btn.text = "Enter the Gray Fog"
	_login_btn.custom_minimum_size = Vector2(0, 44)
	OccultTheme.style_gold_button(_login_btn)
	_login_btn.pressed.connect(_on_login_pressed)
	login_vbox.add_child(_login_btn)


func _make_stat_bar(col: Color, max_v: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false
	bar.add_theme_font_size_override("font_size", 1)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.05, 0.09, 0.9)
	bg.set_content_margin_all(0)
	bg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_content_margin_all(0)
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	bar.custom_minimum_size = Vector2(0, 10)
	bar.max_value = max_v
	return bar


func _add_grid_field(parent: Control, label_text: String, placeholder: String, secret: bool = false) -> LineEdit:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	parent.add_child(vb)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	vb.add_child(lbl)
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.secret = secret
	vb.add_child(le)
	return le


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _populate_rules() -> void:
	if GameState.rules.is_empty():
		return
	for box: Control in [_preset_box, _group_bar, _pathway_grid, _hat_box, _coat_box, _weapon_box, _crest_grid, _origin_box, _trait_box, _artifact_box]:
		_clear_children(box)
	_crest_buttons.clear()
	_group_buttons.clear()
	_pathway_buttons.clear()
	_origin_buttons.clear()
	_trait_buttons.clear()
	_artifact_buttons.clear()
	_hat_buttons.clear()
	_coat_buttons.clear()
	_weapon_buttons.clear()

	var cc: Dictionary = GameState.rules.get("character_creation", {})

	for preset in cc.get("presets", []):
		var btn := Button.new()
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = str(preset.get("name", ""))
		btn.pressed.connect(func() -> void:
			_apply_preset(preset)
		)
		_preset_box.add_child(btn)

	# Group filter pills for all 22 Pathways
	for grp: String in ["ALL", "Illusion & Fate", "War & Storm", "Mind & Light", "Death & Shadow", "Law & Alchemy"]:
		var gbtn := Button.new()
		gbtn.add_theme_font_size_override("font_size", 11)
		gbtn.text = "All (22)" if grp == "ALL" else grp
		var g_key: String = grp
		gbtn.pressed.connect(func() -> void:
			_active_group = g_key
			_rebuild_pathway_cards()
		)
		_group_bar.add_child(gbtn)
		_group_buttons[grp] = gbtn

	var apps: Dictionary = cc.get("appearances", {})
	for h in apps.get("hats", []):
		var hid := str(h.get("id", ""))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.icon = SpriteBank.hero_hat(hid)
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 20)
		btn.text = str(h.get("name", hid)).split(" ")[-1]
		btn.pressed.connect(func() -> void:
			_selected_hat = hid
			_refresh_selections()
		)
		_hat_box.add_child(btn)
		_hat_buttons[hid] = btn

	for co in apps.get("coats", []):
		var cid := str(co.get("id", ""))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = str(co.get("name", cid)).split(" ")[0]
		btn.pressed.connect(func() -> void:
			_selected_coat = cid
			_refresh_selections()
		)
		_coat_box.add_child(btn)
		_coat_buttons[cid] = btn

	for wp in apps.get("weapons", []):
		var wid := str(wp.get("id", ""))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.icon = SpriteBank.hero_weapon(wid)
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 20)
		btn.text = str(wp.get("name", wid)).split(" ")[-1]
		btn.pressed.connect(func() -> void:
			_selected_weapon = wid
			_refresh_selections()
		)
		_weapon_box.add_child(btn)
		_weapon_buttons[wid] = btn

	for crest in cc.get("crests", []):
		var cid := str(crest.get("id", ""))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(56, 52)
		btn.tooltip_text = "%s\n\"%s\"" % [crest.get("name", cid), crest.get("motto", "")]
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sig := OccultSigil.new()
		sig.custom_minimum_size = Vector2(26, 26)
		sig.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		sig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sig.configure("crest", cid, OccultTheme.BORDER_GOLD)
		vb.add_child(sig)
		var nl := Label.new()
		nl.text = str(crest.get("name", cid)).split(" ")[-1]
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.add_theme_font_size_override("font_size", 10)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nl)
		btn.add_child(vb)
		btn.pressed.connect(func() -> void:
			_selected_crest = cid
			_refresh_selections()
		)
		_crest_grid.add_child(btn)
		_crest_buttons[cid] = btn

	var origins: Dictionary = cc.get("origins", {})
	for oid in origins.keys():
		var o: Dictionary = origins[oid]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 12)
		btn.text = "%s (%s) — %s" % [o.get("name", oid), o.get("subtitle", ""), o.get("description", "")]
		btn.pressed.connect(func() -> void:
			_selected_origin = str(oid)
			_refresh_selections()
		)
		_origin_box.add_child(btn)
		_origin_buttons[str(oid)] = btn

	var traits: Dictionary = cc.get("traits", {})
	for tid in traits.keys():
		var tr: Dictionary = traits[tid]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 12)
		btn.text = "%s — %s" % [tr.get("name", tid), tr.get("description", "")]
		btn.pressed.connect(func() -> void:
			_selected_trait = str(tid)
			_refresh_selections()
		)
		_trait_box.add_child(btn)
		_trait_buttons[str(tid)] = btn

	var all_arts: Dictionary = GameState.rules.get("artifacts", {})
	for aid in cc.get("starter_artifacts", []):
		if not all_arts.has(aid):
			continue
		var a: Dictionary = all_arts[aid]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 12)
		btn.text = "%s [Grade %d · +%d Corr] — %s / Drawback: %s" % [
			a.get("name", aid),
			int(a.get("grade", 3)),
			int(a.get("corruption_cost", 0)),
			a.get("buff_summary", ""),
			a.get("drawback_summary", ""),
		]
		btn.pressed.connect(func() -> void:
			_selected_artifact = str(aid)
			_refresh_selections()
		)
		_artifact_box.add_child(btn)
		_artifact_buttons[str(aid)] = btn

	_rebuild_pathway_cards()


func _rebuild_pathway_cards() -> void:
	_clear_children(_pathway_grid)
	_pathway_buttons.clear()

	var pathways: Dictionary = GameState.rules.get("pathways", {})
	for pid_v in pathways.keys():
		var pid := str(pid_v)
		var p: Dictionary = pathways[pid]
		if _active_group != "ALL" and str(p.get("group", "")) != _active_group:
			continue
		var pcol := OccultTheme.pathway_color(pid)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(128, 146)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = "%s (%s · %s)\n%s" % [p.get("name", pid), p.get("tarot_name", ""), p.get("archetype", ""), p.get("summary", "")]

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 3)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var card_img := TextureRect.new()
		card_img.texture = SpriteBank.tarot(pid)
		card_img.custom_minimum_size = Vector2(66, 86)
		card_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card_img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		card_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(card_img)

		var nm := Label.new()
		nm.text = "%s · %s" % [str(p.get("tarot_numeral", "")), str(p.get("name", pid))]
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 11)
		nm.add_theme_color_override("font_color", pcol)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nm)

		var sub := Label.new()
		sub.text = str(p.get("tarot_name", p.get("archetype", "")))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.clip_text = true
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sub)

		btn.pressed.connect(func() -> void:
			_selected_pathway = pid
			var pdata: Dictionary = GameState.rules.get("pathways", {}).get(pid, {})
			if not str(pdata.get("default_hat", "")).is_empty():
				_selected_hat = str(pdata["default_hat"])
			if not str(pdata.get("default_coat", "")).is_empty():
				_selected_coat = str(pdata["default_coat"])
			if not str(pdata.get("default_weapon", "")).is_empty():
				_selected_weapon = str(pdata["default_weapon"])
			_refresh_selections()
			_trigger_pathway_ability_preview(9)
		)
		_pathway_grid.add_child(btn)
		_pathway_buttons[pid] = btn

	_refresh_selections()


func _apply_preset(preset: Dictionary) -> void:
	_username_edit.text = "%s_%d" % [str(preset.get("id", "hero")), int(Time.get_unix_time_from_system()) % 1000]
	_password_edit.text = "crimson_pass"
	_dungeon_edit.text = str(preset.get("dungeon_name", "Occult Vault"))
	_selected_pathway = str(preset.get("pathway_id", "crimson_vanguard"))
	_selected_origin = str(preset.get("origin_id", "nighthawk_defector"))
	_selected_trait = str(preset.get("trait_id", "blood_oath"))
	_selected_crest = str(preset.get("crest_id", "scarlet_eye"))
	_selected_artifact = str(preset.get("starter_artifact_id", "clockwork_monocle"))
	var app: Dictionary = preset.get("appearance", {})
	_selected_hat = str(app.get("hat", "top_hat"))
	_selected_coat = str(app.get("coat", "crimson"))
	_selected_weapon = str(app.get("weapon", "silver_cane_sword"))
	_active_group = "ALL"
	_rebuild_pathway_cards()
	_trigger_pathway_ability_preview(9)


func _style_selectable(map: Dictionary, selected_key: String, col: Color) -> void:
	for k in map.keys():
		var btn: Button = map[k]
		if str(k) == selected_key:
			btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(Color("#2d2116"), col, 2, 8, 6))
			btn.add_theme_color_override("font_color", Color("#fef3c7"))
		else:
			btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(OccultTheme.BG_OBSIDIAN, OccultTheme.BORDER_GOLD_DIM, 1, 8, 6))
			btn.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)


func _refresh_selections() -> void:
	_style_selectable(_group_buttons, _active_group, OccultTheme.BORDER_GOLD_BRIGHT)
	_style_selectable(_hat_buttons, _selected_hat, OccultTheme.BORDER_GOLD_BRIGHT)
	_style_selectable(_coat_buttons, _selected_coat, OccultTheme.BORDER_GOLD_BRIGHT)
	_style_selectable(_weapon_buttons, _selected_weapon, OccultTheme.BORDER_GOLD_BRIGHT)
	_style_selectable(_crest_buttons, _selected_crest, OccultTheme.BORDER_GOLD_BRIGHT)
	_style_selectable(_pathway_buttons, _selected_pathway, OccultTheme.pathway_color(_selected_pathway))
	_style_selectable(_origin_buttons, _selected_origin, OccultTheme.BORDER_GOLD)
	_style_selectable(_trait_buttons, _selected_trait, OccultTheme.BORDER_GOLD)
	_style_selectable(_artifact_buttons, _selected_artifact, OccultTheme.AMBER)

	if _hero_preview != null:
		_hero_preview.configure(
			_selected_pathway,
			{"hat": _selected_hat, "coat": _selected_coat, "weapon": _selected_weapon},
			2.15
		)
		_hero_preview.set_aim_dir(Vector2(1.0, 0.08))

	var p: Dictionary = GameState.rules.get("pathways", {}).get(_selected_pathway, {})
	var s9 := GameState.sequence_info(_selected_pathway, 9)
	var s8 := GameState.sequence_info(_selected_pathway, 8)
	var s7 := GameState.sequence_info(_selected_pathway, 7)
	var stats: Dictionary = s9.get("base_stats", {})

	if _ladder_lbl != null:
		_ladder_lbl.text = "%s (%s · %s)\nSeq 9: %s  ->  Seq 8: %s  ->  Seq 7: %s  ->  %s" % [
			str(p.get("name", _selected_pathway)),
			str(p.get("tarot_name", "")),
			str(p.get("archetype", "")),
			str(s9.get("title", "")),
			str(s8.get("title", "")),
			str(s7.get("title", "")),
			str(p.get("demigod_title", "Seq 4 Demigod")),
		]

	var sig_seqs := [s9, s8, s7]
	for s_i: int in mini(_sig_icon_rects.size(), sig_seqs.size()):
		var sq_ab: Array = sig_seqs[s_i].get("abilities", [])
		if not sq_ab.is_empty():
			var ab0: Dictionary = sq_ab[0]
			_sig_icon_rects[s_i].tooltip_text = "Seq %d · %s: %s" % [9 - s_i, str(ab0.get("name", "")), str(ab0.get("description", ""))]

	for skey in _stat_bars.keys():
		var val := float(stats.get(skey, 0))
		var entry: Dictionary = _stat_bars[skey]
		var bar: ProgressBar = entry["bar"]
		var lbl: Label = entry["lbl"]
		bar.value = minf(bar.max_value, val)
		lbl.text = str(int(val))

	# Populate live 2D anime ability preview buttons for THIS Pathway!
	_clear_children(_skill_test_box)
	_test_atk_btn = Button.new()
	_test_atk_btn.add_theme_font_size_override("font_size", 11)
	_test_atk_btn.text = "Weapon Slash"
	OccultTheme.style_gold_button(_test_atk_btn)
	_test_atk_btn.pressed.connect(_trigger_preview_attack)
	_skill_test_box.add_child(_test_atk_btn)

	for seq_n: int in [9, 8, 7]:
		var sq := GameState.sequence_info(_selected_pathway, seq_n)
		var abs_arr: Array = sq.get("abilities", [])
		if not abs_arr.is_empty():
			var ab: Dictionary = abs_arr[0]
			var b := Button.new()
			b.add_theme_font_size_override("font_size", 11)
			b.text = "Seq%d: %s" % [seq_n, str(ab.get("name", "Skill"))]
			OccultTheme.style_gold_button(b)
			var sn := seq_n
			b.pressed.connect(func() -> void:
				_trigger_pathway_ability_preview(sn)
			)
			_skill_test_box.add_child(b)

	var ult: Variant = p.get("ultimate_ability", null)
	if ult is Dictionary and not ult.is_empty():
		var ub := Button.new()
		ub.add_theme_font_size_override("font_size", 11)
		ub.text = "[E] %s" % str(ult.get("name", "Ultimate"))
		OccultTheme.style_crimson_cta_button(ub)
		ub.pressed.connect(func() -> void:
			_trigger_pathway_ability_preview(0)
		)
		_skill_test_box.add_child(ub)

	var summary_txt := "[color=#e6dcc8]%s[/color]\n" % str(p.get("summary", ""))
	for seq_n: int in [9, 8, 7]:
		var sq := GameState.sequence_info(_selected_pathway, seq_n)
		var abs_arr: Array = sq.get("abilities", [])
		if not abs_arr.is_empty():
			var ab: Dictionary = abs_arr[0]
			summary_txt += "[color=#d8b467]• Seq %d (%s):[/color] %s — %s\n" % [
				seq_n, str(sq.get("title", "")), str(ab.get("name", "")), str(ab.get("description", ""))
			]
	if ult is Dictionary and not ult.is_empty():
		summary_txt += "[color=#ef4444]• Ultimate [E]:[/color] %s — %s" % [str(ult.get("name", "")), str(ult.get("description", ""))]
	_preview_label.text = summary_txt.strip_edges()


func _trigger_pathway_ability_preview(seq_lvl: int) -> void:
	if _hero_preview == null or _preview_vfx_layer == null:
		return
	for c in _preview_vfx_layer.get_children():
		c.queue_free()
	_hero_preview.play_attack(Vector2.RIGHT)
	var p: Dictionary = GameState.rules.get("pathways", {}).get(_selected_pathway, {})
	var vfx_spec: Dictionary = {}
	var t_scale := 0.68
	if seq_lvl == 0 and p.get("ultimate_ability") is Dictionary:
		vfx_spec = p["ultimate_ability"].get("vfx", {})
		t_scale = 0.88
	else:
		var sq := GameState.sequence_info(_selected_pathway, seq_lvl)
		var abs_arr: Array = sq.get("abilities", [])
		if not abs_arr.is_empty():
			vfx_spec = abs_arr[0].get("vfx", {})
			t_scale = 0.65 if seq_lvl == 9 else (0.74 if seq_lvl == 8 else 0.82)
	PathwayAbilityVfx.spawn_ability(_preview_vfx_layer, vfx_spec, Vector2.ZERO, Vector2.RIGHT, t_scale, 22)


func _trigger_preview_attack() -> void:
	if _hero_preview == null or _preview_vfx_layer == null:
		return
	for c in _preview_vfx_layer.get_children():
		c.queue_free()
	_hero_preview.play_attack(Vector2.RIGHT)
	if _selected_weapon == "nighthawk_revolver":
		PixelVfx.spawn(_preview_vfx_layer, "muzzle_flash", 3, Vector2(36, 4), 0.0, 1.4, 18.0, 20, true)
		PixelVfx.spawn(_preview_vfx_layer, "bullet_silver", 4, Vector2(46, 4), 0.0, 1.5, 16.0, 20, true)
	elif _selected_weapon == "crimson_ritual_halberd":
		PixelVfx.spawn(_preview_vfx_layer, "anime_cinder_cleave", 5, Vector2(22, 0), 0.0, 1.15, 14.0, 20, true)
	else:
		PixelVfx.spawn(_preview_vfx_layer, "anime_slash_silver", 5, Vector2(22, 0), 0.0, 1.15, 14.0, 20, true)


func _on_backend_status_changed(online: bool) -> void:
	if _offline_banner != null:
		_offline_banner.visible = not online
	if online and _status_label != null and _status_label.visible:
		_show_error("")


func _on_reconnect_pressed() -> void:
	if _reconnecting:
		return
	_reconnecting = true
	if _reconnect_btn != null:
		_reconnect_btn.disabled = true
	var ok: bool = await GameState.load_rules()
	if not is_inside_tree():
		return
	if _reconnect_btn != null:
		_reconnect_btn.disabled = false
	_reconnecting = false
	if ok:
		GameState.notify("Reconnected to Crimson Sequence backend.", "success")


func _show_error(msg: String) -> void:
	_status_label.text = msg
	_status_label.visible = not msg.is_empty()


func _on_demo_login_pressed() -> void:
	_demo_btn.disabled = true
	_show_error("")
	var res := await ApiClient.demo_login()
	_demo_btn.disabled = false
	if not res["ok"]:
		_show_error(str(res["error_message"]))
		return
	GameState.set_session(res["data"])


func _on_register_pressed() -> void:
	var uname := _username_edit.text.strip_edges()
	var pwd := _password_edit.text
	var dname := _dungeon_edit.text.strip_edges()
	if uname.length() < 3 or pwd.length() < 4 or dname.length() < 3:
		_show_error("Alias (3+), Passphrase (4+), and Sanctum Name (3+) are required.")
		return
	_register_btn.disabled = true
	_show_error("")
	var res := await ApiClient.register_character({
		"username": uname,
		"password": pwd,
		"dungeon_name": dname,
		"pathway_id": _selected_pathway,
		"origin_id": _selected_origin,
		"trait_id": _selected_trait,
		"crest_id": _selected_crest,
		"starter_artifact_id": _selected_artifact,
		"appearance": {
			"hat": _selected_hat,
			"coat": _selected_coat,
			"weapon": _selected_weapon,
		},
	})
	_register_btn.disabled = false
	if not res["ok"]:
		_show_error(str(res["error_message"]))
		return
	GameState.set_session(res["data"])


func _on_login_pressed() -> void:
	var uname := _login_user_edit.text.strip_edges()
	var pwd := _login_pass_edit.text
	if uname.is_empty() or pwd.is_empty():
		_show_error("Enter both username and passphrase.")
		return
	_login_btn.disabled = true
	_show_error("")
	var res := await ApiClient.login(uname, pwd)
	_login_btn.disabled = false
	if not res["ok"]:
		_show_error(str(res["error_message"]))
		return
	GameState.set_session(res["data"])

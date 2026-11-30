extends Control

signal delve_finished_to_hub
signal delve_conquered_to_editor(dungeon_id: String)

const GRID_W := 10
const GRID_H := 10
const TILE_PX := 96.0
const HERO_RADIUS := 18.0
const UNIT_RADIUS := 18.0


class AstrolabeMinimap extends Control:
	var owner_delve: Node = null

	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.52, Color(0.05, 0.04, 0.08, 0.92))
		if owner_delve == null or not is_instance_valid(owner_delve):
			return
		var pad := 6.0
		var cell := (size.x - pad * 2.0) / float(GRID_W)
		for y in GRID_H:
			for x in GRID_W:
				var gp := Vector2i(x, y)
				var st: int = int(owner_delve._fog_state.get(gp, 0))
				if st == 0:
					continue
				var col := Color(0.16, 0.14, 0.22, 0.95) if not owner_delve._walls.has(gp) else Color(0.36, 0.31, 0.42, 0.95)
				if st == 1:
					col.a = 0.45
				draw_rect(Rect2(pad + x * cell, pad + y * cell, cell - 1.0, cell - 1.0), col)
		# Core marker
		if not owner_delve._core.is_empty():
			var cp := Vector2(int(owner_delve._core.get("x", 9)), int(owner_delve._core.get("y", 9)))
			draw_circle(Vector2(pad + (cp.x + 0.5) * cell, pad + (cp.y + 0.5) * cell), 4.0, Color("#ef4444"))
		# Enemies (Visible or known)
		for e: Dictionary in owner_delve._enemies:
			if int(e.get("hp", 0)) <= 0:
				continue
			var ep: Vector2i = owner_delve._world_to_tile(e.get("wpos", Vector2.ZERO))
			if int(owner_delve._fog_state.get(ep, 0)) == 2:
				var cat := str(e.get("category", "monster"))
				var ecol := Color("#fbbf24") if cat == "demigod" else (Color("#a78bfa") if cat == "powered_human" else Color("#f87171"))
				var rad := 4.5 if cat == "demigod" else 3.0
				draw_circle(Vector2(pad + (ep.x + 0.5) * cell, pad + (ep.y + 0.5) * cell), rad, ecol)
		# Allies
		for a: Dictionary in owner_delve._allies:
			if int(a.get("hp", 0)) <= 0:
				continue
			var ap: Vector2 = a.get("wpos", Vector2.ZERO) / TILE_PX
			draw_circle(Vector2(pad + ap.x * cell, pad + ap.y * cell), 2.8, Color("#10b981"))
		# Hero
		var hp_uv: Vector2 = owner_delve._hero_world_pos / TILE_PX
		draw_circle(Vector2(pad + hp_uv.x * cell, pad + hp_uv.y * cell), 3.6, Color("#38bdf8"))


var _session: Dictionary = {}
var _raid_id: String = ""
var _dungeon_id: String = ""
var _turn: int = 0
var _delve_time: float = 0.0
var _finished: bool = false
var _submitting: bool = false
var _army_stance: String = "ADVANCE"  # ADVANCE | ESCORT | HOLD

var _walls: Dictionary = {}
var _tiles_map: Dictionary = {}
var _traps: Dictionary = {}
var _fog_state: Dictionary = {}
var _fog_rects: Dictionary = {}
var _trap_sprites: Dictionary = {}
var _torch_sprites: Array[Sprite2D] = []

var _hero: Dictionary = {}
var _hero_world_pos: Vector2 = Vector2.ZERO
var _hero_pos: Vector2i = Vector2i.ZERO
var _hero_node: LayeredHeroSprite
var _hero_statuses: Dictionary = {}
var _hero_atk_cd: float = 0.0
var _hero_skill_cd: float = 0.0
var _hero_rally_cd: float = 0.0
var _dash_cd: float = 0.0
var _dash_time_left: float = 0.0
var _dash_vel: Vector2 = Vector2.ZERO
var _invuln_timer: float = 0.0
var _frenzy_timer: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT
var _crosshair: Node2D

var _allies: Array[Dictionary] = []
var _ally_nodes: Dictionary = {}
var _enemies: Array[Dictionary] = []
var _enemy_nodes: Dictionary = {}

var _player_projectiles: Array[Dictionary] = []
var _enemy_projectiles: Array[Dictionary] = []

var _core: Dictionary = {}
var _core_world_pos: Vector2 = Vector2.ZERO
var _core_hp_bar: ProgressBar
var _core_crystal: Sprite2D

var _potions: Dictionary = {}
var _used_potions: Array[String] = []
var _replay_log: Array[Dictionary] = []
var _corruption_timer: float = 0.0
var _anim_clock: float = 0.0

var _viewport_container: SubViewportContainer
var _world_root: Node2D
var _camera: Camera2D
var _vignette_rect: ColorRect
var _camera_juice: CameraJuice
var _fx_layer: Node2D

# Victorian HUD Elements
var _hero_portrait_rect: TextureRect
var _title_lbl: Label
var _timer_lbl: Label
var _corr_lbl: Label
var _stance_btn: Button
var _retreat_btn: Button
var _hero_hp_lbl: Label
var _hero_hp_bar: ProgressBar
var _dash_bar: ProgressBar
var _hero_stats_lbl: Label
var _core_hp_lbl: Label
var _core_ui_bar: ProgressBar
var _boss_panel: PanelContainer
var _boss_name_lbl: Label
var _boss_hp_bar: ProgressBar
var _minimap: AstrolabeMinimap
var _squad_box: VBoxContainer
var _skills_box: HBoxContainer
var _potions_box: HBoxContainer
var _log_box: VBoxContainer
var _log_scroll: ScrollContainer
var _q_btn_ref: Button
var _e_btn_ref: Button
var _dash_btn_ref: Button

var _end_overlay: CenterContainer
var _end_title: Label
var _end_body: Label
var _end_rebuild_btn: Button


func _ready() -> void:
	_build_ui()
	GameState.open_delve_requested.connect(start_delve)
	if not GameState.active_delve.is_empty():
		start_delve(GameState.active_delve)


func _build_ui() -> void:
	# Fullscreen Soul Knight Action Viewport
	_viewport_container = SubViewportContainer.new()
	_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport_container.stretch = true
	_viewport_container.gui_input.connect(_on_arena_gui_input)
	add_child(_viewport_container)

	var svp := SubViewport.new()
	svp.handle_input_locally = false
	_viewport_container.add_child(svp)

	_world_root = Node2D.new()
	svp.add_child(_world_root)

	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.05, 1.05)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 9.0
	_world_root.add_child(_camera)

	# Occult Crimson Vignette Shader
	_vignette_rect = ColorRect.new()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/occult_vignette.gdshader")
	mat.set_shader_parameter("corruption_intensity", 0.12)
	_vignette_rect.material = mat
	add_child(_vignette_rect)

	_camera_juice = CameraJuice.new()
	add_child(_camera_juice)
	_camera_juice.call_deferred("bind_target", _viewport_container)

	# TOP-LEFT VICTORIAN PANEL: Circular/Gilded Hero Portrait, HP, Dash, Stats, Corruption & Core
	var tl_panel := PanelContainer.new()
	tl_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl_panel.offset_left = 14
	tl_panel.offset_top = 12
	tl_panel.offset_right = 360
	tl_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 10))
	add_child(tl_panel)

	var tl_vb := VBoxContainer.new()
	tl_vb.add_theme_constant_override("separation", 5)
	tl_panel.add_child(tl_vb)

	var hero_hdr := HBoxContainer.new()
	hero_hdr.add_theme_constant_override("separation", 8)
	tl_vb.add_child(hero_hdr)

	var p_badge := Control.new()
	p_badge.custom_minimum_size = Vector2(64, 64)
	hero_hdr.add_child(p_badge)
	_hero_portrait_rect = TextureRect.new()
	_hero_portrait_rect.position = Vector2(6, 6)
	_hero_portrait_rect.size = Vector2(52, 52)
	_hero_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p_badge.add_child(_hero_portrait_rect)
	var p_frame := TextureRect.new()
	p_frame.texture = SpriteBank.ui("hero_medallion_frame")
	p_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	p_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_badge.add_child(p_frame)

	var hero_bars_vb := VBoxContainer.new()
	hero_bars_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_bars_vb.add_theme_constant_override("separation", 3)
	hero_hdr.add_child(hero_bars_vb)

	_hero_hp_lbl = Label.new()
	_hero_hp_lbl.add_theme_font_size_override("font_size", 12)
	_hero_hp_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	hero_bars_vb.add_child(_hero_hp_lbl)

	_hero_hp_bar = _make_styled_hud_bar(OccultTheme.EMERALD, 11)
	hero_bars_vb.add_child(_hero_hp_bar)

	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 6)
	hero_bars_vb.add_child(dash_row)
	var dl := Label.new()
	dl.text = "Spirit/Dash"
	dl.add_theme_font_size_override("font_size", 10)
	dl.add_theme_color_override("font_color", Color("#38bdf8"))
	dash_row.add_child(dl)
	_dash_bar = _make_styled_hud_bar(Color("#38bdf8"), 8)
	_dash_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dash_row.add_child(_dash_bar)

	_hero_stats_lbl = Label.new()
	_hero_stats_lbl.add_theme_font_size_override("font_size", 11)
	_hero_stats_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_ASH)
	tl_vb.add_child(_hero_stats_lbl)

	var corr_core_hb := HBoxContainer.new()
	corr_core_hb.add_theme_constant_override("separation", 6)
	tl_vb.add_child(corr_core_hb)
	var flask_ic := TextureRect.new()
	flask_ic.texture = SpriteBank.ui("corruption_flask")
	flask_ic.custom_minimum_size = Vector2(22, 22)
	flask_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flask_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flask_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	corr_core_hb.add_child(flask_ic)
	_corr_lbl = Label.new()
	_corr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_corr_lbl.add_theme_font_size_override("font_size", 11)
	corr_core_hb.add_child(_corr_lbl)
	var gauge_ic := TextureRect.new()
	gauge_ic.texture = SpriteBank.ui("corruption_gauge")
	gauge_ic.custom_minimum_size = Vector2(22, 22)
	gauge_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gauge_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gauge_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	corr_core_hb.add_child(gauge_ic)

	_core_hp_lbl = Label.new()
	_core_hp_lbl.add_theme_font_size_override("font_size", 11)
	_core_hp_lbl.add_theme_color_override("font_color", OccultTheme.CRIMSON_BRIGHT)
	corr_core_hb.add_child(_core_hp_lbl)

	_core_ui_bar = _make_styled_hud_bar(OccultTheme.CRIMSON_BRIGHT, 8)
	tl_vb.add_child(_core_ui_bar)

	# TOP-CENTER DEMIGOD BOSS BAR (Concept 8 Winged Skull Banner!)
	var boss_center := CenterContainer.new()
	boss_center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	boss_center.offset_top = 10
	boss_center.offset_bottom = 104
	boss_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(boss_center)

	_boss_panel = PanelContainer.new()
	_boss_panel.custom_minimum_size = Vector2(640, 92)
	var bf_tex := SpriteBank.ui("boss_bar_frame")
	if bf_tex != null:
		var bst := StyleBoxTexture.new()
		bst.texture = bf_tex
		bst.texture_margin_left = 114.0
		bst.texture_margin_right = 114.0
		bst.texture_margin_top = 34.0
		bst.texture_margin_bottom = 20.0
		bst.content_margin_left = 118
		bst.content_margin_right = 118
		bst.content_margin_top = 7
		bst.content_margin_bottom = 20
		_boss_panel.add_theme_stylebox_override("panel", bst)
	else:
		_boss_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 10))
	boss_center.add_child(_boss_panel)

	var boss_vb := VBoxContainer.new()
	boss_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	boss_vb.add_theme_constant_override("separation", 12)
	_boss_panel.add_child(boss_vb)

	_boss_name_lbl = Label.new()
	_boss_name_lbl.text = "DEMIGOD OWNER — SEQ. 4"
	_boss_name_lbl.clip_text = true
	_boss_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_lbl.add_theme_font_size_override("font_size", 12)
	_boss_name_lbl.add_theme_color_override("font_color", Color("#fef3c7"))
	boss_vb.add_child(_boss_name_lbl)

	_boss_hp_bar = _make_styled_hud_bar(OccultTheme.CRIMSON_BRIGHT, 16)
	boss_vb.add_child(_boss_hp_bar)

	# TOP-RIGHT ASTROLABE MINIMAP + DUNGEON TELEMETRY
	var tr_panel := PanelContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -376
	tr_panel.offset_top = 12
	tr_panel.offset_right = -14
	tr_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 10))
	add_child(tr_panel)

	var tr_hb := HBoxContainer.new()
	tr_hb.add_theme_constant_override("separation", 10)
	tr_panel.add_child(tr_hb)

	var tr_left := VBoxContainer.new()
	tr_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr_left.add_theme_constant_override("separation", 6)
	tr_hb.add_child(tr_left)

	_title_lbl = Label.new()
	_title_lbl.text = "DUNGEON DELVE"
	_title_lbl.clip_text = true
	_title_lbl.add_theme_font_size_override("font_size", 14)
	_title_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	tr_left.add_child(_title_lbl)

	_timer_lbl = Label.new()
	_timer_lbl.text = "00:00"
	_timer_lbl.add_theme_font_size_override("font_size", 12)
	_timer_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	tr_left.add_child(_timer_lbl)

	_stance_btn = Button.new()
	_stance_btn.add_theme_font_size_override("font_size", 11)
	_stance_btn.text = "[F] Army: ADVANCE"
	OccultTheme.style_gold_button(_stance_btn)
	_stance_btn.pressed.connect(_cycle_stance)
	tr_left.add_child(_stance_btn)

	_retreat_btn = Button.new()
	_retreat_btn.add_theme_font_size_override("font_size", 11)
	_retreat_btn.text = "Retreat"
	OccultTheme.style_danger_button(_retreat_btn)
	_retreat_btn.pressed.connect(_on_retreat_pressed)
	tr_left.add_child(_retreat_btn)

	# Framed Brass Astrolabe Minimap
	var map_wrap := Control.new()
	map_wrap.custom_minimum_size = Vector2(138, 138)
	tr_hb.add_child(map_wrap)

	_minimap = AstrolabeMinimap.new()
	_minimap.owner_delve = self
	_minimap.anchor_left = 0.24
	_minimap.anchor_top = 0.21
	_minimap.anchor_right = 0.85
	_minimap.anchor_bottom = 0.82
	_minimap.offset_left = 0
	_minimap.offset_top = 0
	_minimap.offset_right = 0
	_minimap.offset_bottom = 0
	map_wrap.add_child(_minimap)

	var ring_ov := TextureRect.new()
	ring_ov.texture = SpriteBank.ui("astrolabe_ring")
	ring_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring_ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring_ov.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring_ov.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ring_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_wrap.add_child(ring_ov)

	# BOTTOM-LEFT ALLIED ARMY SQUAD PANEL (Concept 8 Squad Bar!)
	var bl_panel := PanelContainer.new()
	bl_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl_panel.offset_left = 14
	bl_panel.offset_top = -170
	bl_panel.offset_right = 278
	bl_panel.offset_bottom = -12
	bl_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 10))
	add_child(bl_panel)

	var bl_vb := VBoxContainer.new()
	bl_vb.add_theme_constant_override("separation", 4)
	bl_panel.add_child(bl_vb)

	var sq_hdr := Label.new()
	sq_hdr.text = "YOUR ALLIED ARMY SQUAD"
	sq_hdr.add_theme_font_size_override("font_size", 11)
	sq_hdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	bl_vb.add_child(sq_hdr)

	_squad_box = VBoxContainer.new()
	_squad_box.add_theme_constant_override("separation", 4)
	bl_vb.add_child(_squad_box)

	# BOTTOM-CENTER VICTORIAN SCROLLED HOTBAR (Weapon, Sidearm, Dash, Pathway Q, Ultimate E)
	var bot_center := CenterContainer.new()
	bot_center.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_center.offset_top = -102
	bot_center.offset_bottom = -8
	bot_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_center)

	var hotbar_card := PanelContainer.new()
	var hk_tex := SpriteBank.ui("hotkey_bar_frame")
	if hk_tex != null:
		var hkst := StyleBoxTexture.new()
		hkst.texture = hk_tex
		hkst.texture_margin_left = 66.0
		hkst.texture_margin_right = 66.0
		hkst.texture_margin_top = 20.0
		hkst.texture_margin_bottom = 16.0
		hkst.content_margin_left = 70
		hkst.content_margin_right = 70
		hkst.content_margin_top = 14
		hkst.content_margin_bottom = 12
		hotbar_card.add_theme_stylebox_override("panel", hkst)
	else:
		hotbar_card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 9))
	bot_center.add_child(hotbar_card)

	_skills_box = HBoxContainer.new()
	_skills_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_skills_box.add_theme_constant_override("separation", 8)
	hotbar_card.add_child(_skills_box)

	# BOTTOM-RIGHT CRYSTAL POTION RACK (1-4 Quick Belt)
	var rack_panel := PanelContainer.new()
	rack_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	rack_panel.offset_left = -312
	rack_panel.offset_top = -102
	rack_panel.offset_right = -14
	rack_panel.offset_bottom = -12
	var rk_tex := SpriteBank.ui("potion_rack_frame")
	if rk_tex != null:
		var rkst := StyleBoxTexture.new()
		rkst.texture = rk_tex
		rkst.set_texture_margin_all(14.0)
		rkst.content_margin_left = 14
		rkst.content_margin_right = 14
		rkst.content_margin_top = 12
		rkst.content_margin_bottom = 12
		rack_panel.add_theme_stylebox_override("panel", rkst)
	else:
		rack_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 8))
	add_child(rack_panel)

	_potions_box = HBoxContainer.new()
	_potions_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_potions_box.add_theme_constant_override("separation", 6)
	rack_panel.add_child(_potions_box)

	# BOTTOM-RIGHT COMPACT COMBAT CHRONICLE (Elevated cleanly above Potion Rack)
	var log_panel := PanelContainer.new()
	log_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	log_panel.offset_left = -312
	log_panel.offset_top = -238
	log_panel.offset_right = -14
	log_panel.offset_bottom = -110
	log_panel.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("parchment", 8))
	add_child(log_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 4)
	log_panel.add_child(lvb)
	var lhdr := Label.new()
	lhdr.text = "WASD: Move | LMB/J: Atk | Space: Dash | Q/E: Skills"
	lhdr.add_theme_font_size_override("font_size", 10)
	lhdr.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	lvb.add_child(lhdr)
	_log_scroll = ScrollContainer.new()
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(_log_scroll)
	_log_box = VBoxContainer.new()
	_log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_box.add_theme_constant_override("separation", 3)
	_log_scroll.add_child(_log_box)

	# VICTORY / DEFEAT OVERLAY
	_end_overlay = CenterContainer.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.visible = false
	_end_overlay.z_index = 45
	add_child(_end_overlay)

	var end_card := PanelContainer.new()
	end_card.custom_minimum_size = Vector2(560, 0)
	end_card.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 24))
	_end_overlay.add_child(end_card)
	var evb := VBoxContainer.new()
	evb.add_theme_constant_override("separation", 12)
	end_card.add_child(evb)

	_end_title = Label.new()
	_end_title.add_theme_font_size_override("font_size", 24)
	_end_title.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	evb.add_child(_end_title)

	_end_body = Label.new()
	_end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	evb.add_child(_end_body)

	var e_btns := HBoxContainer.new()
	e_btns.add_theme_constant_override("separation", 10)
	evb.add_child(e_btns)

	_end_rebuild_btn = Button.new()
	_end_rebuild_btn.text = "Manage & Fortify Conquered Sanctum"
	OccultTheme.style_crimson_cta_button(_end_rebuild_btn)
	_end_rebuild_btn.pressed.connect(func() -> void:
		_end_overlay.visible = false
		delve_conquered_to_editor.emit(_dungeon_id)
	)
	e_btns.add_child(_end_rebuild_btn)

	var hub_btn := Button.new()
	hub_btn.text = "Return to Sanctum Hub"
	OccultTheme.style_gold_button(hub_btn)
	hub_btn.pressed.connect(func() -> void:
		_end_overlay.visible = false
		delve_finished_to_hub.emit()
	)
	e_btns.add_child(hub_btn)


func _make_styled_hud_bar(col: Color, h: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.add_theme_font_size_override("font_size", 1)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.05, 0.1, 0.92)
	bg.set_content_margin_all(0)
	bg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_content_margin_all(0)
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	bar.custom_minimum_size = Vector2(0, h)
	return bar


func start_delve(session: Dictionary) -> void:
	_session = session
	_raid_id = str(session.get("raid_id", ""))
	_dungeon_id = str(session.get("dungeon_id", ""))
	_turn = 0
	_delve_time = 0.0
	_corruption_timer = 0.0
	_finished = false
	_submitting = false
	_end_overlay.visible = false
	_hero_statuses.clear()
	_hero_atk_cd = 0.0
	_hero_skill_cd = 0.0
	_hero_rally_cd = 0.0
	_dash_cd = 0.0
	_dash_time_left = 0.0
	_invuln_timer = 0.0
	_frenzy_timer = 0.0
	_used_potions.clear()
	_replay_log.clear()
	_walls.clear()
	_tiles_map.clear()
	_traps.clear()
	_fog_state.clear()
	_fog_rects.clear()
	_trap_sprites.clear()
	_torch_sprites.clear()
	_ally_nodes.clear()
	_enemy_nodes.clear()
	_player_projectiles.clear()
	_enemy_projectiles.clear()

	if _world_root != null:
		for c in _world_root.get_children():
			if c != _camera:
				c.queue_free()
	for c in _log_box.get_children():
		c.queue_free()

	_hero = _session.get("hero", {}).duplicate(true)
	_potions = _hero.get("consumables", {}).duplicate(true)
	var ent: Array = _session.get("entrance", [0, 0])
	_hero_pos = Vector2i(int(ent[0]), int(ent[1]))
	_hero_world_pos = _tile_center(_hero_pos)
	_core = _session.get("core", {"x": 9, "y": 9, "hp": 75, "max_hp": 75, "def": 2}).duplicate(true)
	_core_world_pos = _tile_center(Vector2i(int(_core["x"]), int(_core["y"])))

	if _hero_portrait_rect != null:
		_hero_portrait_rect.texture = SpriteBank.hero_portrait(str(_hero.get("pathway_id", "crimson_vanguard")), str(_hero.get("username", "")))

	var layout: Dictionary = _session.get("layout", {})
	for t in layout.get("tiles", []):
		var pos := Vector2i(int(t.get("x", 0)), int(t.get("y", 0)))
		var tt := str(t.get("type", "FLOOR"))
		_tiles_map[pos] = t
		if tt == "WALL":
			_walls[pos] = true
		elif tt == "TRAP":
			_traps[pos] = {"trap_id": str(t.get("entity_id", "")), "spent": false}
		_fog_state[pos] = 0

	_build_world_visuals()
	_spawn_army()
	_spawn_enemies()

	_fx_layer = Node2D.new()
	_fx_layer.z_index = 25
	_world_root.add_child(_fx_layer)

	_crosshair = _create_crosshair()
	_fx_layer.add_child(_crosshair)

	_title_lbl.text = "%s" % str(_session.get("dungeon_name", "Sanctum"))
	var corr_score := int(_session.get("corruption_score", 0))
	var corr_tier := str(_session.get("corruption_tier", {}).get("id", "STABLE"))
	_corr_lbl.text = "Corruption: %d [%s]" % [corr_score, corr_tier]
	_corr_lbl.add_theme_color_override("font_color", OccultTheme.corruption_color(corr_tier))

	var mat := _vignette_rect.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("corruption_intensity", clampf(float(corr_score) / 140.0 * 0.65, 0.08, 0.72))

	_build_hotbar_buttons()
	_append_log("Breached %s (%d allies vs Monsters, Powered Humans & Demigod Owner)!" % [str(_session.get("dungeon_name", "")), _allies.size()], OccultTheme.BORDER_GOLD_BRIGHT)
	_record_event("DELVE_START", "ATTACKER", [_hero_pos.x, _hero_pos.y], "Started interactive Victorian Soul Knight delve.")
	_update_fog_of_war()
	_refresh_hud()


func _tile_center(pos: Vector2i) -> Vector2:
	return Vector2(pos.x * TILE_PX + TILE_PX * 0.5, pos.y * TILE_PX + TILE_PX * 0.5)


func _world_to_tile(wp: Vector2) -> Vector2i:
	return Vector2i(int(floor(wp.x / TILE_PX)), int(floor(wp.y / TILE_PX)))


func _create_crosshair() -> Node2D:
	var c := Node2D.new()
	c.z_index = 32
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array([Vector2(0, -10), Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0)])
	poly.color = Color(0.85, 0.7, 0.4, 0.35)
	c.add_child(poly)
	var dot := Polygon2D.new()
	dot.polygon = PackedVector2Array([Vector2(-3, -3), Vector2(3, -3), Vector2(3, 3), Vector2(-3, 3)])
	dot.color = OccultTheme.CRIMSON_BRIGHT
	c.add_child(dot)
	return c


func _build_world_visuals() -> void:
	var void_bg := ColorRect.new()
	void_bg.position = Vector2(-TILE_PX * 3.0, -TILE_PX * 3.0)
	void_bg.size = Vector2((GRID_W + 6) * TILE_PX, (GRID_H + 6) * TILE_PX)
	void_bg.color = Color("#0a0810")
	void_bg.z_index = -2
	void_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_root.add_child(void_bg)

	# Full Top-Down Gothic Castle Exterior Perimeter (crenellation ridge, north facade windows, side/south ramparts)
	for bx in range(-1, GRID_W + 1):
		var top_batt := Sprite2D.new()
		top_batt.texture = SpriteBank.tile("castle_wall_battlement")
		top_batt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		top_batt.centered = false
		top_batt.position = Vector2(bx * TILE_PX, -2.0 * TILE_PX)
		if top_batt.texture != null:
			top_batt.scale = Vector2(TILE_PX / float(top_batt.texture.get_width()), TILE_PX / float(top_batt.texture.get_height()))
		top_batt.z_index = 1
		_world_root.add_child(top_batt)

	for nx in GRID_W:
		var nw := Sprite2D.new()
		nw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		nw.centered = false
		nw.position = Vector2(nx * TILE_PX, -TILE_PX)
		if nx in [2, 5, 8]:
			nw.texture = SpriteBank.tile("castle_wall_window")
			var beam := Sprite2D.new()
			beam.texture = SpriteBank.tile("castle_window_light")
			beam.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			beam.centered = false
			beam.position = Vector2(nx * TILE_PX - 8.0, -4.0)
			if beam.texture != null:
				beam.scale = Vector2((TILE_PX + 16.0) / float(beam.texture.get_width()), (TILE_PX * 1.45) / float(beam.texture.get_height()))
			beam.modulate = Color(1.0, 1.0, 1.0, 0.30)
			beam.z_index = 3
			_world_root.add_child(beam)
		elif nx in [1, 4, 7]:
			nw.texture = SpriteBank.tile("castle_wall_banner")
		else:
			nw.texture = SpriteBank.tile("castle_wall_north")
		if nw.texture != null:
			nw.scale = Vector2(TILE_PX / float(nw.texture.get_width()), TILE_PX / float(nw.texture.get_height()))
		nw.z_index = 1
		_world_root.add_child(nw)

		if nx in [0, 3, 6, 9]:
			var nt := Sprite2D.new()
			nt.texture = SpriteBank.tile_sheet("wall_torch")
			nt.hframes = 4
			nt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			nt.position = Vector2(nx * TILE_PX + TILE_PX * 0.5, -TILE_PX * 0.32)
			nt.scale = Vector2(1.8, 1.8)
			nt.z_index = 4
			_world_root.add_child(nt)
			_torch_sprites.append(nt)

	for py in range(-1, GRID_H + 1):
		for sx in [-1, GRID_W]:
			var sw := Sprite2D.new()
			sw.texture = SpriteBank.tile("castle_wall_battlement")
			sw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sw.centered = false
			sw.position = Vector2(sx * TILE_PX, py * TILE_PX)
			if sw.texture != null:
				sw.scale = Vector2(TILE_PX / float(sw.texture.get_width()), TILE_PX / float(sw.texture.get_height()))
			sw.z_index = 2
			_world_root.add_child(sw)

	for sx in GRID_W:
		var bw := Sprite2D.new()
		bw.texture = SpriteBank.tile("castle_wall_battlement")
		bw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bw.centered = false
		bw.position = Vector2(sx * TILE_PX, GRID_H * TILE_PX)
		if bw.texture != null:
			bw.scale = Vector2(TILE_PX / float(bw.texture.get_width()), TILE_PX / float(bw.texture.get_height()))
		bw.z_index = 2
		_world_root.add_child(bw)

	var core_pos := Vector2i(int(_core.get("x", 9)), int(_core.get("y", 9)))
	var def_pid := str(_session.get("demigod_boss", {}).get("pathway_id", ""))
	var stone_tint := Color.WHITE.lerp(OccultTheme.pathway_color(def_pid), 0.14) if not def_pid.is_empty() else Color.WHITE

	for y in GRID_H:
		for x in GRID_W:
			var pos := Vector2i(x, y)
			var t: Dictionary = _tiles_map.get(pos, {"type": "FLOOR", "entity_id": null})
			var tt := str(t.get("type", "FLOOR"))
			var eid := str(t.get("entity_id", ""))

			var sp := Sprite2D.new()
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.centered = false
			sp.position = Vector2(x * TILE_PX, y * TILE_PX)

			if tt == "WALL":
				sp.texture = SpriteBank.tile("castle_wall_battlement")
			elif tt == "ENTRANCE":
				sp.texture = SpriteBank.tile("castle_floor_0")
			elif tt == "CORE":
				sp.texture = SpriteBank.tile("castle_dais_step")
			elif tt == "ARTIFACT":
				sp.texture = SpriteBank.tile("castle_dais_step")
			elif tt == "TRAP":
				sp.texture = SpriteBank.tile("castle_floor_0")
				sp.modulate = stone_tint
			else:
				if x == core_pos.x and y < core_pos.y and absi(y - core_pos.y) <= 3:
					sp.texture = SpriteBank.tile("castle_carpet_cross" if y == core_pos.y - 2 else "castle_carpet_v")
				elif absi(x - core_pos.x) <= 1 and absi(y - core_pos.y) <= 1:
					sp.texture = SpriteBank.tile("castle_dais_step")
				else:
					sp.texture = SpriteBank.tile("castle_floor_0" if (x + y) % 2 == 0 else "castle_floor_1")
					sp.modulate = stone_tint
			if sp.texture != null:
				sp.scale = Vector2(TILE_PX / float(sp.texture.get_width()), TILE_PX / float(sp.texture.get_height()))
			_world_root.add_child(sp)

			if tt == "WALL" and (x + y) % 3 == 0:
				var wt := Sprite2D.new()
				wt.texture = SpriteBank.tile_sheet("wall_torch")
				wt.hframes = 4
				wt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				wt.position = _tile_center(pos) - Vector2(0, 6)
				wt.scale = Vector2(1.8, 1.8)
				wt.z_index = 4
				_world_root.add_child(wt)
				_torch_sprites.append(wt)
			elif tt == "ENTRANCE":
				var gsp := Sprite2D.new()
				gsp.texture = SpriteBank.tile("castle_gate")
				gsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				gsp.position = _tile_center(pos) - Vector2(0, 4)
				gsp.scale = Vector2(1.42, 1.42)
				gsp.z_index = 2
				_world_root.add_child(gsp)
			elif tt == "CORE":
				var tsp_throne := Sprite2D.new()
				tsp_throne.texture = SpriteBank.tile("castle_throne_dark")
				tsp_throne.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				tsp_throne.position = _tile_center(pos) - Vector2(0, 4)
				tsp_throne.scale = Vector2(1.15, 1.15)
				tsp_throne.z_index = 3
				_world_root.add_child(tsp_throne)

				var braz_tex := SpriteBank.tile_sheet("castle_brazier")
				if braz_tex != null:
					for bx_off in [-34.0, 34.0]:
						var bsp := Sprite2D.new()
						bsp.texture = braz_tex
						bsp.hframes = 4
						bsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
						bsp.position = _tile_center(pos) + Vector2(bx_off, 8.0)
						bsp.scale = Vector2(1.5, 1.5)
						bsp.z_index = 4
						_world_root.add_child(bsp)
						_torch_sprites.append(bsp)

				_core_crystal = Sprite2D.new()
				_core_crystal.texture = SpriteBank.artifact("crown_of_the_crimson_moon")
				_core_crystal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				_core_crystal.position = _tile_center(pos) - Vector2(0, 14)
				_core_crystal.scale = Vector2(1.85, 1.85)
				_core_crystal.z_index = 9
				_world_root.add_child(_core_crystal)
			elif tt == "ARTIFACT":
				var psp := Sprite2D.new()
				psp.texture = SpriteBank.tile("artifact_pedestal")
				psp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				psp.position = _tile_center(pos)
				if psp.texture != null:
					psp.scale = Vector2(TILE_PX / float(psp.texture.get_width()), TILE_PX / float(psp.texture.get_height()))
				psp.z_index = 2
				_world_root.add_child(psp)
				if not eid.is_empty():
					var asp := Sprite2D.new()
					asp.texture = SpriteBank.artifact(eid)
					asp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					asp.position = _tile_center(pos) - Vector2(0, 8)
					asp.scale = Vector2(1.85, 1.85)
					asp.z_index = 4
					_world_root.add_child(asp)
			elif tt == "TRAP":
				var rune_tex := SpriteBank.tile("cathedral_rune_trap")
				if rune_tex == null:
					rune_tex = SpriteBank.tile("trap_plate")
				if rune_tex != null:
					var rtsp := Sprite2D.new()
					rtsp.texture = rune_tex
					rtsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					rtsp.position = _tile_center(pos)
					rtsp.scale = Vector2(TILE_PX / float(rune_tex.get_width()), TILE_PX / float(rune_tex.get_height()))
					rtsp.z_index = 2
					_world_root.add_child(rtsp)
				if not eid.is_empty():
					var tsp := Sprite2D.new()
					tsp.texture = SpriteBank.trap(eid)
					tsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					tsp.position = _tile_center(pos)
					tsp.scale = Vector2(1.65, 1.65)
					tsp.z_index = 3
					tsp.modulate.a = 0.65
					_world_root.add_child(tsp)
					_trap_sprites[pos] = tsp

			var fog := ColorRect.new()
			fog.position = Vector2(x * TILE_PX, y * TILE_PX)
			fog.size = Vector2(TILE_PX, TILE_PX)
			fog.color = Color(0.03, 0.025, 0.05, 0.86)
			fog.z_index = 20
			fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_world_root.add_child(fog)
			_fog_rects[pos] = fog

	_core_hp_bar = _make_unit_hp_bar(OccultTheme.CRIMSON_BRIGHT, 64.0, 6.0)
	_core_hp_bar.position = _core_world_pos + Vector2(-32, -44)
	_core_hp_bar.z_index = 14
	_world_root.add_child(_core_hp_bar)

	_hero_node = LayeredHeroSprite.new()
	_hero_node.z_index = 12
	_hero_node.position = _hero_world_pos
	_world_root.add_child(_hero_node)
	_hero_node.configure(str(_hero.get("pathway_id", "crimson_vanguard")), _hero.get("appearance", {}), 1.45)
	_camera.position = _hero_world_pos


func _spawn_army() -> void:
	_allies.clear()
	var units: Array = _session.get("army_units", [])
	var open_slots: Array[Vector2i] = []
	var visited := {_hero_pos: true}
	var q: Array[Vector2i] = [_hero_pos]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0)]
	while not q.is_empty() and open_slots.size() < units.size():
		var cur: Vector2i = q.pop_front()
		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if nxt.x >= 0 and nxt.x < GRID_W and nxt.y >= 0 and nxt.y < GRID_H:
				if not _walls.has(nxt) and not visited.has(nxt):
					visited[nxt] = true
					q.append(nxt)
					if nxt != _hero_pos and not _has_guardian_at(nxt):
						open_slots.append(nxt)

	for idx in units.size():
		var u: Dictionary = units[idx]
		var st: Dictionary = u.get("stats", {})
		var spos := open_slots[idx] if idx < open_slots.size() else _hero_pos
		var wpos := _tile_center(spos)
		var ally := {
			"instance_id": str(u.get("instance_id", "ally_%d" % idx)),
			"unit_id": str(u.get("unit_id", "")),
			"unit_type": str(u.get("unit_type", "human")),
			"name": str(u.get("name", "Operative")),
			"role": str(u.get("role", "melee")),
			"attack_range": int(u.get("attack_range", 1)),
			"x": spos.x,
			"y": spos.y,
			"wpos": wpos,
			"hp": int(st.get("max_hp", 75)),
			"max_hp": int(st.get("max_hp", 75)),
			"atk": int(st.get("atk", 15)),
			"def": int(st.get("def", 5)),
			"atk_cd": 0.25 * idx,
		}
		_allies.append(ally)

		var nd := Node2D.new()
		nd.position = wpos
		nd.z_index = 11
		var sp := Sprite2D.new()
		var tex := SpriteBank.army_sheet(str(ally["unit_id"]))
		sp.texture = tex
		sp.hframes = 4 if (tex != null and tex.get_width() >= 128) else 1
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var scl := 0.94 if (tex != null and tex.get_height() >= 60) else 1.28
		sp.scale = Vector2(scl, scl)
		nd.add_child(sp)
		var bar := _make_unit_hp_bar(OccultTheme.EMERALD, 46.0, 5.0)
		bar.position = Vector2(-23, 28)
		nd.add_child(bar)
		_world_root.add_child(nd)
		_ally_nodes[str(ally["instance_id"])] = {"node": nd, "sprite": sp, "hp_bar": bar}


func _spawn_enemies() -> void:
	_enemies.clear()
	for g in _session.get("guardians", []):
		var eg: Dictionary = g.duplicate(true)
		var pos := Vector2i(int(eg.get("x", 0)), int(eg.get("y", 0)))
		var wpos := _tile_center(pos)
		eg["wpos"] = wpos
		eg["atk_cd"] = randf_range(0.4, 1.1)
		eg["stun_t"] = 0.0
		eg["aggro"] = false
		eg["cast_count"] = 0
		eg["phase2"] = false
		_enemies.append(eg)

		var cat := str(eg.get("category", "monster"))
		var nd := Node2D.new()
		nd.position = wpos
		nd.z_index = 12 if cat == "demigod" else 11

		if cat == "demigod" or cat == "powered_human":
			var aura_poly := Polygon2D.new()
			var r_px := 34.0 if cat == "demigod" else 22.0
			var pts := PackedVector2Array()
			for k in 16:
				pts.append(Vector2.from_angle(float(k) * TAU / 16.0) * Vector2(r_px, r_px * 0.55) + Vector2(0, 18))
			aura_poly.polygon = pts
			aura_poly.color = Color(0.94, 0.27, 0.27, 0.28) if cat == "demigod" else Color(0.65, 0.54, 0.98, 0.24)
			nd.add_child(aura_poly)

		var sp := Sprite2D.new()
		var tex := SpriteBank.monster_sheet(str(eg.get("entity_id", "")))
		sp.texture = tex
		sp.hframes = 4 if (tex != null and tex.get_width() >= 128) else 1
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var scl := 0.94 if (tex != null and tex.get_height() >= 60) else 1.32
		if cat == "demigod":
			scl = 0.96 if (tex != null and tex.get_height() >= 90) else 1.55
		sp.scale = Vector2(scl, scl)
		nd.add_child(sp)

		var tier_lbl := Label.new()
		if cat == "demigod":
			tier_lbl.text = "DEMIGOD OWNER"
			tier_lbl.add_theme_color_override("font_color", Color("#fbbf24"))
		elif cat == "powered_human":
			tier_lbl.text = "BEYONDER"
			tier_lbl.add_theme_color_override("font_color", Color("#c084fc"))
		if cat != "monster":
			tier_lbl.position = Vector2(-52, -46 if cat == "demigod" else -38)
			tier_lbl.custom_minimum_size = Vector2(104, 16)
			tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tier_lbl.add_theme_font_size_override("font_size", 9)
			tier_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
			tier_lbl.add_theme_constant_override("outline_size", 3)
			nd.add_child(tier_lbl)

		var bar_col := Color("#fbbf24") if cat == "demigod" else (Color("#a78bfa") if cat == "powered_human" else OccultTheme.CRIMSON_BRIGHT)
		var bar := _make_unit_hp_bar(bar_col, 62.0 if cat == "demigod" else 48.0, 5.0)
		bar.position = Vector2(-31 if cat == "demigod" else -24, 34 if cat == "demigod" else 28)
		nd.add_child(bar)
		_world_root.add_child(nd)
		_enemy_nodes[str(eg["id"])] = {"node": nd, "sprite": sp, "hp_bar": bar}


func _make_unit_hp_bar(col: Color, w: float = 44.0, h: float = 5.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.add_theme_font_size_override("font_size", 1)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.04, 0.08, 0.92)
	bg.set_content_margin_all(0)
	bar.add_theme_stylebox_override("background", bg)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_content_margin_all(0)
	bar.add_theme_stylebox_override("fill", sb)
	bar.position = Vector2(-w * 0.5, 28)
	bar.custom_minimum_size = Vector2(w, h)
	bar.size = Vector2(w, h)
	return bar


func _has_guardian_at(pos: Vector2i) -> bool:
	for e in _enemies:
		if int(e["hp"]) > 0 and int(e["x"]) == pos.x and int(e["y"]) == pos.y:
			return true
	return false


func _find_enemy_by_id(eid: String) -> Dictionary:
	for e in _enemies:
		if str(e["id"]) == eid:
			return e
	return {}


func _find_demigod_enemy() -> Dictionary:
	for e in _enemies:
		if str(e.get("category", "")) == "demigod":
			return e
	return {}


func _update_fog_of_war() -> void:
	for p in _fog_state.keys():
		if int(_fog_state[p]) == 2:
			_fog_state[p] = 1

	var vision_sources: Array[Vector2] = [_hero_world_pos]
	for a in _allies:
		if int(a["hp"]) > 0:
			vision_sources.append(a["wpos"])

	for y in GRID_H:
		for x in GRID_W:
			var p := Vector2i(x, y)
			var tc := _tile_center(p)
			for src in vision_sources:
				if tc.distance_to(src) <= TILE_PX * 3.9:
					_fog_state[p] = 2
					break
			if not _fog_rects.has(p):
				continue
			var st := int(_fog_state.get(p, 0))
			var rect: ColorRect = _fog_rects[p]
			if st == 2:
				rect.color.a = 0.0
			elif st == 1:
				rect.color.a = 0.42
			else:
				rect.color.a = 0.86

	for eid in _enemy_nodes.keys():
		var e := _find_enemy_by_id(eid)
		var nd: Node2D = _enemy_nodes[eid]["node"]
		if e.is_empty() or int(e["hp"]) <= 0:
			nd.visible = false
		else:
			var ep := _world_to_tile(e["wpos"])
			var vis := int(_fog_state.get(ep, 0)) == 2
			nd.visible = vis
			if vis:
				e["aggro"] = true


func _spawn_popup_world(wpos: Vector2, txt: String, col: Color, big: bool = false) -> void:
	if _fx_layer == null:
		return
	FloatingCombatText.spawn(_fx_layer, wpos + Vector2(0, -24), txt, col, big)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	if _viewport_container == null or _camera == null:
		return _hero_world_pos
	var half := _viewport_container.size * 0.5
	return _camera.get_screen_center_position() + (screen_pos - half) / _camera.zoom


func _on_arena_gui_input(event: InputEvent) -> void:
	if not visible or _finished or _submitting:
		return
	if event is InputEventMouseButton and event.pressed:
		var world_click := _screen_to_world(event.position)
		if world_click.distance_squared_to(_hero_world_pos) > 4.0:
			_aim_dir = (world_click - _hero_world_pos).normalized()
			if _hero_node != null:
				_hero_node.set_aim_dir(_aim_dir)
		if event.button_index == MOUSE_BUTTON_LEFT:
			_perform_hero_attack()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_trigger_dash()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _finished or _submitting:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_J:
				_perform_hero_attack()
			KEY_SPACE, KEY_SHIFT:
				_trigger_dash()
			KEY_Q:
				_cast_pathway_skill()
			KEY_E:
				_cast_rally_skill()
			KEY_F:
				_cycle_stance()
			KEY_1:
				_use_potion_index(0)
			KEY_2:
				_use_potion_index(1)
			KEY_3:
				_use_potion_index(2)
			KEY_4:
				_use_potion_index(3)
			_:
				return
		get_viewport().set_input_as_handled()


func _is_blocked_circle(wp: Vector2, rad: float) -> bool:
	var min_x := TILE_PX * 0.28
	var max_x := (GRID_W - 0.28) * TILE_PX
	var min_y := TILE_PX * 0.28
	var max_y := (GRID_H - 0.28) * TILE_PX
	if wp.x < min_x or wp.x > max_x or wp.y < min_y or wp.y > max_y:
		return true
	var offsets: Array[Vector2] = [Vector2(-rad, -rad), Vector2(rad, -rad), Vector2(-rad, rad), Vector2(rad, rad)]
	for o: Vector2 in offsets:
		var gp := _world_to_tile(wp + o)
		if gp.x < 0 or gp.x >= GRID_W or gp.y < 0 or gp.y >= GRID_H:
			return true
		if _walls.has(gp):
			return true
	return false


func _move_with_slide(pos: Vector2, delta_vec: Vector2, rad: float) -> Vector2:
	var cur := pos
	var try_x := Vector2(cur.x + delta_vec.x, cur.y)
	if not _is_blocked_circle(try_x, rad):
		cur.x = try_x.x
	var try_y := Vector2(cur.x, cur.y + delta_vec.y)
	if not _is_blocked_circle(try_y, rad):
		cur.y = try_y.y
	return cur


func _attempt_hero_step(delta: Vector2i) -> void:
	if _finished or _submitting or _hero.is_empty():
		return
	_turn += 1
	_hero_world_pos = _move_with_slide(_hero_world_pos, Vector2(delta.x, delta.y) * (TILE_PX * 0.65), HERO_RADIUS)
	_hero_pos = _world_to_tile(_hero_world_pos)
	if _hero_node != null:
		_hero_node.position = _hero_world_pos
	_check_trap_at(_hero_pos, _hero, "Hero", _hero_world_pos)
	_update_fog_of_war()
	_refresh_hud()


func _perform_hero_attack() -> void:
	if _finished or _submitting or _hero.is_empty() or _hero_atk_cd > 0.0:
		return
	var wpn_id := str(_hero.get("appearance", {}).get("weapon", "silver_cane_sword"))
	var is_ranged := wpn_id.contains("revolver") or int(_hero.get("attack_range", 1)) >= 2
	_hero_atk_cd = 0.24 if is_ranged else (0.40 if wpn_id.contains("halberd") else 0.28)
	_turn += 1

	var d := _aim_dir.normalized() if _aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	if _hero_node != null:
		_hero_node.play_attack(d)

	if is_ranged:
		if _fx_layer != null:
			PixelVfx.spawn(_fx_layer, "muzzle_flash", 3, _hero_world_pos + d * 28.0, d.angle(), 1.35, 22.0, 26, true)
			_spawn_player_projectile(_hero_world_pos + d * 24.0, d * 640.0, int(_hero.get("atk", 26)), false, false)
		_camera_juice.add_trauma(0.14)
		_record_event("HERO_SHOT", "ATTACKER", [_hero_pos.x, _hero_pos.y], "Fired Nighthawk silver round.")
		return

	var is_halberd := wpn_id.contains("halberd")
	var reach := 125.0 if is_halberd else 94.0
	var slash_name := "anime_cinder_cleave" if is_halberd else "anime_slash_silver"
	if _fx_layer != null:
		PixelVfx.spawn(_fx_layer, slash_name, 5, _hero_world_pos + d * (reach * 0.45), d.angle(), 1.05 if is_halberd else 0.92, 16.0, 26, true)

	for i in range(_enemy_projectiles.size() - 1, -1, -1):
		var pr: Dictionary = _enemy_projectiles[i]
		var to_b: Vector2 = pr["pos"] - _hero_world_pos
		if to_b.length() <= reach and (to_b.normalized().dot(d) >= -0.1):
			PixelVfx.spawn(_fx_layer, "fx_hit_spark", 4, pr["pos"], 0.0, 1.1, 24.0, 27, true)
			_spawn_popup_world(pr["pos"], "PARRY!", Color("#38bdf8"))
			pr["node"].queue_free()
			_enemy_projectiles.remove_at(i)

	var hits := 0
	var base_atk := int(round(float(_hero.get("atk", 24)) * (1.25 if is_halberd else 1.0)))
	for e in _enemies:
		if int(e["hp"]) <= 0:
			continue
		var to_e: Vector2 = e["wpos"] - _hero_world_pos
		if to_e.length() <= reach and (to_e.length() < 26.0 or to_e.normalized().dot(d) >= -0.15):
			_damage_enemy(e, base_atk, "ATTACKER", d * 24.0)
			hits += 1

	if _core_world_pos.distance_to(_hero_world_pos) <= reach + 18.0:
		_damage_core(base_atk, "ATTACKER")
		hits += 1

	_camera_juice.add_trauma(0.24 if hits > 0 else 0.1)


func _spawn_player_projectile(pos: Vector2, vel: Vector2, raw_dmg: int, from_ally: bool = false, explosive: bool = false) -> void:
	if _fx_layer == null:
		return
	var sp := Sprite2D.new()
	var tex := SpriteBank.vfx_sheet("bullet_silver")
	sp.texture = tex
	sp.hframes = 4
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = pos
	sp.rotation = vel.angle()
	sp.scale = Vector2(1.75 if explosive else 1.45, 1.75 if explosive else 1.45)
	if explosive:
		sp.modulate = Color("#fb923c")
	_fx_layer.add_child(sp)
	_player_projectiles.append({
		"node": sp,
		"pos": pos,
		"vel": vel,
		"dmg": raw_dmg,
		"life": 1.35,
		"from_ally": from_ally,
		"explosive": explosive,
	})


func _spawn_enemy_projectile(pos: Vector2, vel: Vector2, raw_dmg: int, tint: Color = Color.WHITE) -> void:
	if _fx_layer == null:
		return
	var sp := Sprite2D.new()
	var tex := SpriteBank.vfx_sheet("fx_enemy_bolt")
	sp.texture = tex
	sp.hframes = 4
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = pos
	sp.rotation = vel.angle()
	sp.scale = Vector2(1.45, 1.45)
	sp.modulate = tint
	_fx_layer.add_child(sp)
	_enemy_projectiles.append({
		"node": sp,
		"pos": pos,
		"vel": vel,
		"dmg": raw_dmg,
		"life": 2.4,
	})


func _trigger_dash() -> void:
	if _finished or _submitting or _dash_cd > 0.0:
		return
	_dash_cd = 1.15
	_invuln_timer = 0.25
	var move_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_dir.x += 1.0
	var d := move_dir.normalized() if move_dir.length_squared() > 0.01 else _aim_dir
	_dash_vel = d * 600.0
	_dash_time_left = 0.16
	if _fx_layer != null:
		PixelVfx.spawn(_fx_layer, "fx_dash_dust", 4, _hero_world_pos + Vector2(0, 14), d.angle(), 1.4, 18.0, 24)


func _cast_pathway_skill() -> void:
	if _finished or _submitting or _hero_skill_cd > 0.0:
		return
	_hero_skill_cd = 4.0
	_turn += 1
	var ab: Dictionary = {}
	var abs_list: Array = _hero.get("abilities", [])
	if not abs_list.is_empty():
		ab = abs_list[-1]
	var skill_label := str(ab.get("name", "Pathway Surge"))
	var vfx_spec: Dictionary = ab.get("vfx", {})
	var radius := maxf(135.0, float(vfx_spec.get("radius", 155.0)))
	var center := _hero_world_pos + _aim_dir * 64.0
	if _fx_layer != null:
		PathwayAbilityVfx.spawn_ability(_fx_layer, vfx_spec, center, _aim_dir, 1.05, 28)
	_camera_juice.add_trauma(float(vfx_spec.get("shake", 0.55)))

	var dmg := int(round(float(_hero.get("atk", 24)) * 2.05 + 24.0))
	for e in _enemies:
		if int(e["hp"]) > 0 and (e["wpos"].distance_to(center) <= radius or e["wpos"].distance_to(_hero_world_pos) <= radius * 0.85):
			_damage_enemy(e, dmg, "SKILL", (e["wpos"] - _hero_world_pos).normalized() * 34.0)
			e["stun_t"] = maxf(float(e.get("stun_t", 0.0)), 1.25)

	if _core_world_pos.distance_to(center) <= radius or _core_world_pos.distance_to(_hero_world_pos) <= radius * 0.9:
		_damage_core(dmg, "SKILL")

	_append_log("Cast %s!" % skill_label, OccultTheme.pathway_color(str(_hero.get("pathway_id", ""))))
	_record_event("SKILL_CAST", "ATTACKER", [_hero_pos.x, _hero_pos.y], "Cast %s." % skill_label, dmg)


func _cast_rally_skill() -> void:
	if _finished or _submitting or _hero_rally_cd > 0.0:
		return
	_hero_rally_cd = 6.0
	_frenzy_timer = 4.5
	var p_data: Dictionary = _hero.get("pathway", {})
	var ult: Variant = p_data.get("ultimate_ability", null)
	var ult_dict: Dictionary = ult if ult is Dictionary else {}
	var ult_name := str(ult_dict.get("name", "Pathway Ultimate & War Cry"))
	var vfx_spec: Dictionary = ult_dict.get("vfx", {})
	var radius := maxf(175.0, float(vfx_spec.get("radius", 195.0)))
	var center := _hero_world_pos + _aim_dir * 42.0

	if _fx_layer != null:
		PathwayAbilityVfx.spawn_ability(_fx_layer, vfx_spec, center, _aim_dir, 1.25, 29)
		PixelVfx.spawn(_fx_layer, "fx_heal_aura", 6, _hero_world_pos, 0.0, 1.4, 16.0, 27, true)
	_camera_juice.add_trauma(maxf(0.6, float(vfx_spec.get("shake", 0.75))))

	var dmg := int(round(float(_hero.get("atk", 24)) * 2.55 + 32.0))
	for e in _enemies:
		if int(e["hp"]) > 0 and e["wpos"].distance_to(center) <= radius:
			_damage_enemy(e, dmg, "ULTIMATE", (e["wpos"] - _hero_world_pos).normalized() * 40.0)
			e["stun_t"] = maxf(float(e.get("stun_t", 0.0)), 1.5)
	if _core_world_pos.distance_to(center) <= radius:
		_damage_core(dmg, "ULTIMATE")

	var heal_amt := 26
	_hero["hp"] = mini(int(_hero["max_hp"]), int(_hero["hp"]) + heal_amt)
	_spawn_popup_world(_hero_world_pos, "+%d %s!" % [heal_amt, ult_name.split(" ")[0]], OccultTheme.EMERALD, true)
	for a in _allies:
		if int(a["hp"]) > 0:
			a["hp"] = mini(int(a["max_hp"]), int(a["hp"]) + heal_amt)
			if _fx_layer != null:
				PixelVfx.spawn(_fx_layer, "fx_heal_aura", 6, a["wpos"], 0.0, 1.15, 16.0, 27, true)
	_append_log("ULTIMATE: %s! Healed +%d & Squad Frenzy!" % [ult_name, heal_amt], OccultTheme.EMERALD)
	_record_event("ULTIMATE_CAST", "ATTACKER", [_hero_pos.x, _hero_pos.y], "Unleashed %s." % ult_name, dmg)


func _use_potion_index(idx: int) -> void:
	if _finished or _submitting:
		return
	var pots := _available_potion_ids()
	if idx < 0 or idx >= pots.size():
		return
	var pid := pots[idx]
	_potions[pid] = maxi(0, int(_potions[pid]) - 1)
	_used_potions.append(pid)
	var pinfo := GameState.consumable_info(pid)

	if pid == "crimson_firebomb":
		var target_pos := _hero_world_pos + _aim_dir * 135.0
		var best := _nearest_enemy_to(_hero_world_pos, 280.0)
		if not best.is_empty():
			target_pos = best["wpos"]
		if _fx_layer != null:
			PixelVfx.spawn(_fx_layer, "fx_firebomb", 6, target_pos, 0.0, 1.7, 16.0, 27, true)
		_camera_juice.add_trauma(0.6)
		for e in _enemies:
			if int(e["hp"]) > 0 and e["wpos"].distance_to(target_pos) <= 165.0:
				_damage_enemy(e, 55, "FIREBOMB")
		if _core_world_pos.distance_to(target_pos) <= 165.0:
			_damage_core(45, "FIREBOMB")
		_append_log("Hurled Alchemical Firebomb!", OccultTheme.AMBER)
	else:
		if _fx_layer != null:
			PixelVfx.spawn(_fx_layer, "fx_heal_aura", 6, _hero_world_pos, 0.0, 1.45, 16.0, 27, true)
		for eff in pinfo.get("effects", []):
			var op := str(eff.get("opcode", ""))
			if op == "heal":
				var h := int(eff.get("amount", 40))
				_hero["hp"] = mini(int(_hero["max_hp"]), int(_hero["hp"]) + h)
				_spawn_popup_world(_hero_world_pos, "+%d HP" % h, OccultTheme.EMERALD, true)
			elif op == "stat_mod":
				var stat := str(eff.get("stat", ""))
				if stat == "atk":
					_hero["atk"] = int(_hero.get("atk", 24)) + int(eff.get("value", 4))
				elif stat == "def":
					_hero["def"] = int(_hero.get("def", 6)) + int(eff.get("value", 4))
			elif op == "disarm_trap":
				_hero["disarm_charges"] = int(_hero.get("disarm_charges", 0)) + int(eff.get("charges", 2))
				_spawn_popup_world(_hero_world_pos, "+DISARM!", Color("#38bdf8"))
		_append_log("Used %s." % str(pinfo.get("name", pid)), OccultTheme.EMERALD)

	_record_event("CONSUMABLE_USED", "ATTACKER", [_hero_pos.x, _hero_pos.y], "Activated %s." % str(pinfo.get("name", pid)))
	_build_hotbar_buttons()
	_refresh_hud()


func _cycle_stance() -> void:
	if _army_stance == "ADVANCE":
		_army_stance = "ESCORT"
	elif _army_stance == "ESCORT":
		_army_stance = "HOLD"
	else:
		_army_stance = "ADVANCE"
	_stance_btn.text = "[F] Army: %s" % _army_stance
	_append_log("Army Squad stance -> %s." % _army_stance, OccultTheme.EMERALD)


func _damage_enemy(enemy: Dictionary, raw: int, src: String, knock: Vector2 = Vector2.ZERO) -> int:
	if int(enemy["hp"]) <= 0:
		return 0
	var def_v := int(enemy.get("def", 2))
	var dealt := maxi(2, raw - int(floor(float(def_v) * 0.4)))
	enemy["hp"] = maxi(0, int(enemy["hp"]) - dealt)
	if knock.length_squared() > 1.0:
		enemy["wpos"] = _move_with_slide(enemy["wpos"], knock, UNIT_RADIUS)
	var eid := str(enemy["id"])
	if _enemy_nodes.has(eid):
		var sp: Sprite2D = _enemy_nodes[eid]["sprite"]
		sp.modulate = Color(2.2, 0.5, 0.5)
		var tw := sp.create_tween()
		tw.tween_property(sp, "modulate", Color.WHITE, 0.14)
	if _fx_layer != null:
		PixelVfx.spawn(_fx_layer, "fx_hit_spark", 4, enemy["wpos"], 0.0, 1.25, 22.0, 27, true)
	_spawn_popup_world(enemy["wpos"], "-%d" % dealt, OccultTheme.BORDER_GOLD_BRIGHT, dealt >= 34)

	# Demigod Boss Phase 2 Awakening at <= 50% HP!
	if str(enemy.get("category", "")) == "demigod" and not bool(enemy.get("phase2", false)) and int(enemy["hp"]) > 0 and float(enemy["hp"]) <= float(enemy["max_hp"]) * 0.5:
		enemy["phase2"] = true
		_spawn_popup_world(enemy["wpos"], "DEMIGOD AWAKENING!", Color("#fbbf24"), true)
		_append_log("DEMIGOD %s enters Phase II!" % str(enemy["name"]), Color("#fbbf24"))
		for r_i in 6:
			var ba := float(r_i) * TAU / 6.0
			_spawn_enemy_projectile(enemy["wpos"], Vector2.from_angle(ba) * 235.0, int(enemy.get("atk", 24)), Color("#fbbf24"))

	if int(enemy["hp"]) <= 0:
		var heal_kill := int(_hero.get("on_kill_heal", 0))
		if heal_kill > 0:
			_hero["hp"] = mini(int(_hero["max_hp"]), int(_hero["hp"]) + heal_kill)
			_spawn_popup_world(_hero_world_pos, "+%d" % heal_kill, OccultTheme.EMERALD)
		_append_log("%s vanquished by %s!" % [str(enemy["name"]), src], OccultTheme.EMERALD)
		_record_event("MONSTER_SLAIN", src, [_world_to_tile(enemy["wpos"]).x, _world_to_tile(enemy["wpos"]).y], "%s defeated." % str(enemy["name"]), dealt)
	return dealt


func _damage_core(raw: int, src: String) -> int:
	if int(_core["hp"]) <= 0 or _finished:
		return 0
	var dealt := maxi(3, raw - int(_core.get("def", 2)))
	_core["hp"] = maxi(0, int(_core["hp"]) - dealt)
	_camera_juice.add_trauma(0.32)
	if _fx_layer != null:
		PixelVfx.spawn(_fx_layer, "fx_hit_spark", 4, _core_world_pos, 0.0, 1.5, 22.0, 27, true)
	_spawn_popup_world(_core_world_pos, "-%d CORE!" % dealt, OccultTheme.CRIMSON_BRIGHT, true)
	_record_event("CORE_DAMAGE", src, [int(_core["x"]), int(_core["y"])], "Dungeon Core struck for %d." % dealt, dealt)
	if int(_core["hp"]) <= 0:
		_finish_delve("VICTORY")
	return dealt


func _damage_hero(raw: int, src: String) -> void:
	if _invuln_timer > 0.0 or _finished:
		return
	var dealt := maxi(2, raw - int(floor(float(_hero.get("def", 6)) * 0.45)))
	_hero["hp"] = maxi(0, int(_hero["hp"]) - dealt)
	_invuln_timer = 0.28
	_camera_juice.add_trauma(0.36)
	if _hero_node != null:
		_hero_node.play_hit_flash()
	_spawn_popup_world(_hero_world_pos, "-%d" % dealt, OccultTheme.CRIMSON_BRIGHT, dealt >= 20)
	_append_log("%s hit you for %d!" % [src, dealt], OccultTheme.CRIMSON_BRIGHT)
	if int(_hero["hp"]) <= 0:
		_finish_delve("DEFEAT")


func _check_trap_at(pos: Vector2i, victim: Dictionary, label: String, wpos: Vector2) -> void:
	if not _traps.has(pos) or bool(_traps[pos]["spent"]):
		return
	_traps[pos]["spent"] = true
	if _trap_sprites.has(pos):
		_trap_sprites[pos].modulate.a = 0.25
	var trap := GameState.trap_info(str(_traps[pos]["trap_id"]))
	if int(_hero.get("disarm_charges", 0)) > 0 and label == "Hero":
		_hero["disarm_charges"] = int(_hero["disarm_charges"]) - 1
		_spawn_popup_world(wpos, "DISARMED!", Color("#38bdf8"))
		_append_log("Disarmed %s cleanly!" % str(trap.get("name", "Trap")), OccultTheme.EMERALD)
		return
	var dmg := 12
	for eff in trap.get("effects", []):
		if str(eff.get("opcode", "")) == "damage":
			dmg = int(eff.get("amount", 12))
	victim["hp"] = maxi(0, int(victim["hp"]) - dmg)
	_camera_juice.add_trauma(0.38)
	if _fx_layer != null:
		PixelVfx.spawn(_fx_layer, "anime_cinder_cleave", 5, wpos, 0.0, 0.85, 16.0, 26, true)
	_spawn_popup_world(wpos, "-%d TRAP!" % dmg, OccultTheme.CRIMSON_BRIGHT)
	_append_log("%s triggered %s (-%d HP)!" % [label, str(trap.get("name", "Trap")), dmg], OccultTheme.CRIMSON_BRIGHT)
	if label == "Hero" and int(_hero["hp"]) <= 0:
		_finish_delve("DEFEAT")


func _process(delta: float) -> void:
	if not visible or _finished or _submitting or _hero.is_empty() or _core.is_empty():
		return

	_delve_time += delta
	_anim_clock += delta
	_hero_atk_cd = maxf(0.0, _hero_atk_cd - delta)
	_hero_skill_cd = maxf(0.0, _hero_skill_cd - delta)
	_hero_rally_cd = maxf(0.0, _hero_rally_cd - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_invuln_timer = maxf(0.0, _invuln_timer - delta)
	_frenzy_timer = maxf(0.0, _frenzy_timer - delta)

	var anim_f := int(floor(_anim_clock * 7.5)) % 4
	for ts in _torch_sprites:
		ts.frame = anim_f
	if _core_crystal != null:
		_core_crystal.position.y = _core_world_pos.y - 8.0 + sin(_anim_clock * 3.2) * 3.5

	var mouse_world := _screen_to_world(get_local_mouse_position())
	if _crosshair != null:
		_crosshair.position = mouse_world
	if mouse_world.distance_squared_to(_hero_world_pos) > 25.0:
		_aim_dir = (mouse_world - _hero_world_pos).normalized()
		if _hero_node != null:
			_hero_node.set_aim_dir(_aim_dir)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _viewport_container.get_global_rect().size.is_zero_approx():
		var mlocal := get_local_mouse_position()
		if mlocal.y > 84.0 and mlocal.y < size.y - 115.0 and _hero_atk_cd <= 0.0:
			_perform_hero_attack()

	var moving := false
	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		_hero_world_pos = _move_with_slide(_hero_world_pos, _dash_vel * delta, HERO_RADIUS)
		moving = true
	else:
		var move_vec := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move_vec.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move_vec.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move_vec.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move_vec.x += 1.0
		if move_vec.length_squared() > 0.01:
			_hero_world_pos = _move_with_slide(_hero_world_pos, move_vec.normalized() * 242.0 * delta, HERO_RADIUS)
			moving = true

	_hero_pos = _world_to_tile(_hero_world_pos)
	if _hero_node != null:
		_hero_node.position = _hero_world_pos
		_hero_node.set_moving(moving)
	if _camera != null:
		_camera.position = _hero_world_pos + _aim_dir * 32.0
	_check_trap_at(_hero_pos, _hero, "Hero", _hero_world_pos)

	_tick_allies_realtime(delta, anim_f)
	if _finished:
		return

	_tick_enemies_realtime(delta, anim_f)
	if _finished:
		return

	_tick_projectiles(delta, anim_f)
	if _finished:
		return

	var corr_tier: Dictionary = _session.get("corruption_tier", {})
	var surge_p := float(corr_tier.get("surge_chance_per_tick", 0.0))
	if surge_p > 0.0:
		_corruption_timer += delta
		if _corruption_timer >= 6.5:
			_corruption_timer = 0.0
			for e in _enemies:
				if int(e["hp"]) > 0:
					_damage_enemy(e, 10, "CORRUPTION")
			_damage_core(8, "CORRUPTION")
			_append_log("ABYSSAL CORRUPTION SURGE! Hoarded relics revolt!", OccultTheme.CRIMSON_BRIGHT)

	_update_fog_of_war()
	_refresh_hud()


func _tick_allies_realtime(delta: float, anim_f: int) -> void:
	var speed_mult := 1.45 if _frenzy_timer > 0.0 else 1.0
	for idx in _allies.size():
		var a: Dictionary = _allies[idx]
		var aid := str(a["instance_id"])
		if int(a["hp"]) <= 0:
			if _ally_nodes.has(aid):
				_ally_nodes[aid]["node"].visible = false
			continue

		a["atk_cd"] = maxf(0.0, float(a["atk_cd"]) - delta * speed_mult)
		var awp: Vector2 = a["wpos"]
		var a_range := float(a.get("attack_range", 1)) * TILE_PX * 0.92
		var role := str(a.get("role", "melee"))
		var nearest_e := _nearest_enemy_to(awp, 460.0)

		if (role == "healer" or role == "summoner") and float(a["atk_cd"]) <= 0.0:
			if int(_hero["hp"]) < int(_hero["max_hp"]) - 12 and awp.distance_to(_hero_world_pos) <= 230.0:
				a["atk_cd"] = 2.0
				var heal_v := 14 if role == "summoner" else 18
				_hero["hp"] = mini(int(_hero["max_hp"]), int(_hero["hp"]) + heal_v)
				if _fx_layer != null:
					PixelVfx.spawn(_fx_layer, "fx_heal_aura", 6, _hero_world_pos, 0.0, 1.2, 16.0, 26, true)
				_spawn_popup_world(_hero_world_pos, "+%d" % heal_v, OccultTheme.EMERALD)
				if role == "healer":
					continue

		if float(a["atk_cd"]) <= 0.0:
			if not nearest_e.is_empty() and awp.distance_to(nearest_e["wpos"]) <= a_range:
				a["atk_cd"] = 0.85
				var dir: Vector2 = (nearest_e["wpos"] - awp).normalized()
				if int(a.get("attack_range", 1)) >= 2:
					_spawn_player_projectile(awp + dir * 18.0, dir * 520.0, int(a["atk"]), true, role == "siege")
				else:
					if _fx_layer != null:
						PixelVfx.spawn(_fx_layer, "anime_slash_silver", 5, awp + dir * 28.0, dir.angle(), 0.72, 18.0, 26, true)
					_damage_enemy(nearest_e, int(a["atk"]), str(a["name"]), dir * 14.0)
			elif _army_stance == "ADVANCE" and awp.distance_to(_core_world_pos) <= a_range + 16.0:
				a["atk_cd"] = 0.9
				_damage_core(int(a["atk"]), str(a["name"]))
				if _finished:
					return

		var goal := awp
		if _army_stance == "ESCORT":
			var ang := float(idx) * 1.65 + _anim_clock * 0.4
			goal = _hero_world_pos + Vector2(cos(ang), sin(ang)) * 68.0
		elif _army_stance == "ADVANCE":
			if not nearest_e.is_empty():
				goal = nearest_e["wpos"]
			else:
				goal = _core_world_pos

		var stop_dist := a_range * 0.72 if (_army_stance == "ADVANCE" and not nearest_e.is_empty()) else 28.0
		var diff := goal - awp
		if _army_stance != "HOLD" and diff.length() > stop_dist:
			var vel := diff.normalized() * 175.0 * delta
			a["wpos"] = _move_with_slide(awp, vel, UNIT_RADIUS * 0.85)
			if _ally_nodes.has(aid):
				_ally_nodes[aid]["sprite"].flip_h = (diff.x < 0.0)

		if _ally_nodes.has(aid):
			var nd: Node2D = _ally_nodes[aid]["node"]
			nd.position = a["wpos"]
			var sp: Sprite2D = _ally_nodes[aid]["sprite"]
			if sp.hframes >= 4:
				sp.frame = (anim_f + idx) % 4


func _tick_enemies_realtime(delta: float, anim_f: int) -> void:
	for idx in _enemies.size():
		var e: Dictionary = _enemies[idx]
		var eid := str(e["id"])
		if int(e["hp"]) <= 0:
			continue
		if float(e.get("stun_t", 0.0)) > 0.0:
			e["stun_t"] = maxf(0.0, float(e["stun_t"]) - delta)
			continue
		if not bool(e.get("aggro", false)):
			if e["wpos"].distance_to(_hero_world_pos) <= TILE_PX * 3.5:
				e["aggro"] = true
			else:
				continue

		e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.5)) - delta)
		var ewp: Vector2 = e["wpos"]
		var target := _closest_hero_or_ally(ewp)
		var twp: Vector2 = target["wpos"]
		var to_t := twp - ewp
		var dist := to_t.length()
		var rng := int(e.get("attack_range", 1))
		var cat := str(e.get("category", "monster"))
		var is_boss := cat == "demigod" or str(e.get("tier", "")) == "boss"
		var eff_range := float(rng) * TILE_PX * 0.92 if rng >= 2 else 68.0

		if dist <= eff_range and float(e["atk_cd"]) <= 0.0:
			e["atk_cd"] = 1.35 if cat == "demigod" else (1.55 if cat == "powered_human" else (1.75 if rng >= 2 else 1.25))
			e["cast_count"] = int(e.get("cast_count", 0)) + 1
			var dir := to_t.normalized() if dist > 1.0 else Vector2.LEFT

			# Cast signature enemy anime ability periodically!
			var e_abs: Array = e.get("abilities", [])
			if (cat == "demigod" or cat == "powered_human") and not e_abs.is_empty() and int(e["cast_count"]) % 2 == 0 and _fx_layer != null:
				var e_vfx: Dictionary = e_abs[0].get("vfx", {})
				PathwayAbilityVfx.spawn_ability(_fx_layer, e_vfx, twp, dir, 0.85 if cat == "demigod" else 0.55, 26)

			if rng >= 2:
				var col := Color("#fbbf24") if cat == "demigod" else (Color("#c084fc") if cat == "powered_human" else Color.WHITE)
				_spawn_enemy_projectile(ewp + dir * 20.0, dir * (250.0 if is_boss else 210.0), int(e.get("atk", 16)), col)
				if cat == "powered_human":
					_spawn_enemy_projectile(ewp + dir * 20.0, dir.rotated(0.24) * 215.0, int(e.get("atk", 16)), col)
				elif is_boss:
					_spawn_enemy_projectile(ewp + dir * 20.0, dir.rotated(0.32) * 235.0, int(e.get("atk", 18)), col)
					_spawn_enemy_projectile(ewp + dir * 20.0, dir.rotated(-0.32) * 235.0, int(e.get("atk", 18)), col)
			else:
				if _fx_layer != null:
					PixelVfx.spawn(_fx_layer, "fx_hit_spark", 4, twp, 0.0, 1.1, 20.0, 26, true)
				if str(target["kind"]) == "hero":
					_damage_hero(int(e.get("atk", 16)), str(e.get("name", "Guardian")))
				else:
					var ally: Dictionary = target["ally"]
					var ad := maxi(2, int(e.get("atk", 16)) - int(ally.get("def", 4)))
					ally["hp"] = maxi(0, int(ally["hp"]) - ad)
					_spawn_popup_world(ally["wpos"], "-%d" % ad, OccultTheme.CRIMSON_BRIGHT)
		elif dist > eff_range * 0.78:
			var spd := 124.0 if is_boss else (130.0 if cat == "powered_human" else 108.0)
			e["wpos"] = _move_with_slide(ewp, to_t.normalized() * spd * delta, UNIT_RADIUS)
			if _enemy_nodes.has(eid):
				_enemy_nodes[eid]["sprite"].flip_h = (to_t.x < 0.0)

		if _enemy_nodes.has(eid):
			var nd: Node2D = _enemy_nodes[eid]["node"]
			nd.position = e["wpos"]
			var sp: Sprite2D = _enemy_nodes[eid]["sprite"]
			if sp.hframes >= 4:
				sp.frame = (anim_f + idx) % 4


func _tick_projectiles(delta: float, anim_f: int) -> void:
	for i in range(_player_projectiles.size() - 1, -1, -1):
		var pr: Dictionary = _player_projectiles[i]
		pr["life"] = float(pr["life"]) - delta
		var np: Vector2 = pr["pos"] + pr["vel"] * delta
		pr["pos"] = np
		var nd: Sprite2D = pr["node"]
		nd.position = np
		nd.frame = anim_f

		var gp := _world_to_tile(np)
		var remove_shot := float(pr["life"]) <= 0.0 or _walls.has(gp)
		var hit_pos := np
		if not remove_shot:
			for e in _enemies:
				if int(e["hp"]) > 0 and np.distance_to(e["wpos"]) <= 28.0:
					if bool(pr.get("explosive", false)):
						if _fx_layer != null:
							PixelVfx.spawn(_fx_layer, "fx_firebomb", 6, e["wpos"], 0.0, 1.15, 18.0, 27, true)
						for e2 in _enemies:
							if int(e2["hp"]) > 0 and e2["wpos"].distance_to(e["wpos"]) <= 98.0:
								_damage_enemy(e2, int(pr["dmg"]), "BOMBARDIER")
					else:
						_damage_enemy(e, int(pr["dmg"]), "ALLY" if bool(pr["from_ally"]) else "REVOLVER", pr["vel"].normalized() * 14.0)
					remove_shot = true
					break
		if not remove_shot and np.distance_to(_core_world_pos) <= 34.0:
			_damage_core(int(pr["dmg"]), "ALLY" if bool(pr["from_ally"]) else "REVOLVER")
			remove_shot = true

		if remove_shot:
			if _walls.has(gp) and _fx_layer != null:
				PixelVfx.spawn(_fx_layer, "fx_hit_spark", 4, hit_pos, 0.0, 0.85, 22.0, 26, true)
			nd.queue_free()
			_player_projectiles.remove_at(i)

	for i in range(_enemy_projectiles.size() - 1, -1, -1):
		var pr: Dictionary = _enemy_projectiles[i]
		pr["life"] = float(pr["life"]) - delta
		var np: Vector2 = pr["pos"] + pr["vel"] * delta
		pr["pos"] = np
		var nd: Sprite2D = pr["node"]
		nd.position = np
		nd.frame = anim_f

		var gp := _world_to_tile(np)
		var remove_shot := float(pr["life"]) <= 0.0 or _walls.has(gp)
		if not remove_shot and np.distance_to(_hero_world_pos) <= 22.0:
			_damage_hero(int(pr["dmg"]), "Occult Bolt")
			remove_shot = true
		if not remove_shot:
			for a in _allies:
				if int(a["hp"]) > 0 and np.distance_to(a["wpos"]) <= 22.0:
					var ad := maxi(2, int(pr["dmg"]) - int(a.get("def", 4)))
					a["hp"] = maxi(0, int(a["hp"]) - ad)
					_spawn_popup_world(a["wpos"], "-%d" % ad, OccultTheme.CRIMSON_BRIGHT)
					remove_shot = true
					break

		if remove_shot:
			nd.queue_free()
			_enemy_projectiles.remove_at(i)


func _nearest_enemy_to(from_wp: Vector2, max_d: float) -> Dictionary:
	var best := {}
	var best_d := max_d
	for e in _enemies:
		if int(e["hp"]) > 0:
			var d := from_wp.distance_to(e["wpos"])
			if d < best_d:
				best_d = d
				best = e
	return best


func _closest_hero_or_ally(from_wp: Vector2) -> Dictionary:
	var best_kind := "hero"
	var best_ally := {}
	var best_wp := _hero_world_pos
	var best_d := from_wp.distance_to(_hero_world_pos)
	for a in _allies:
		if int(a["hp"]) > 0:
			var d := from_wp.distance_to(a["wpos"])
			if d < best_d:
				best_d = d
				best_kind = "ally"
				best_ally = a
				best_wp = a["wpos"]
	return {"kind": best_kind, "ally": best_ally, "wpos": best_wp}


func _available_potion_ids() -> Array[String]:
	var arr: Array[String] = []
	for pid in _potions.keys():
		if int(_potions[pid]) > 0:
			arr.append(str(pid))
	return arr


func _make_icon_action_btn(icon_tex: Texture2D, key_lbl: String, tip: String, is_ult: bool = false) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(56, 56)
	btn.icon = icon_tex
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	btn.add_theme_constant_override("icon_max_width", 32)
	btn.add_theme_font_size_override("font_size", 10)
	btn.text = key_lbl
	btn.tooltip_text = tip
	if is_ult:
		OccultTheme.style_crimson_cta_button(btn)
		btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(Color("#541219"), OccultTheme.BORDER_GOLD_BRIGHT, 2, 4, 3))
		btn.add_theme_stylebox_override("hover", OccultTheme.make_button_style(Color("#781822"), Color("#fde68a"), 2, 4, 3))
		btn.add_theme_stylebox_override("pressed", OccultTheme.make_button_style(Color("#380a0f"), OccultTheme.CRIMSON_BRIGHT, 2, 4, 3))
	else:
		OccultTheme.style_gold_button(btn)
		btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(Color("#2a2114"), OccultTheme.BORDER_GOLD, 2, 4, 3))
		btn.add_theme_stylebox_override("hover", OccultTheme.make_button_style(Color("#3a2d19"), OccultTheme.BORDER_GOLD_BRIGHT, 2, 4, 3))
		btn.add_theme_stylebox_override("pressed", OccultTheme.make_button_style(Color("#1f180e"), OccultTheme.BORDER_GOLD_BRIGHT, 2, 4, 3))
	return btn


func _build_hotbar_buttons() -> void:
	for c in _skills_box.get_children():
		c.queue_free()
	for c in _potions_box.get_children():
		c.queue_free()

	var lmb_tex := SpriteBank.ui("icon_lmb_blade")
	var atk_btn := _make_icon_action_btn(lmb_tex, "LMB", "Primary Attack [LMB / J]")
	atk_btn.pressed.connect(_perform_hero_attack)
	_skills_box.add_child(atk_btn)

	var rmb_btn := _make_icon_action_btn(SpriteBank.ui("icon_rmb_revolver"), "RMB", "Spirit Sidearm Strike [LMB / J]")
	rmb_btn.pressed.connect(_perform_hero_attack)
	_skills_box.add_child(rmb_btn)

	_dash_btn_ref = _make_icon_action_btn(SpriteBank.ui("icon_space_dash"), "SPC", "Phantom Dash [Space / RMB]")
	_dash_btn_ref.pressed.connect(_trigger_dash)
	_skills_box.add_child(_dash_btn_ref)

	var abs_list: Array = _hero.get("abilities", [])
	var sk_label := str(abs_list[-1].get("name", "Pathway Skill")) if not abs_list.is_empty() else "Pathway Skill"
	_q_btn_ref = _make_icon_action_btn(SpriteBank.ui("icon_q_slash"), "Q", "[Q] %s" % sk_label)
	_q_btn_ref.pressed.connect(_cast_pathway_skill)
	_skills_box.add_child(_q_btn_ref)

	var p_data: Dictionary = _hero.get("pathway", {})
	var ult: Variant = p_data.get("ultimate_ability", null)
	var ult_label := str(ult.get("name", "Ultimate")) if ult is Dictionary else "War Cry"
	_e_btn_ref = _make_icon_action_btn(SpriteBank.ui("icon_e_burst"), "E", "[E] %s (Ultimate)" % ult_label, true)
	_e_btn_ref.pressed.connect(_cast_rally_skill)
	_skills_box.add_child(_e_btn_ref)

	var pots := _available_potion_ids()
	for idx in mini(4, pots.size()):
		var po_id := pots[idx]
		var pinfo := GameState.consumable_info(po_id)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(58, 60)
		var rtex := SpriteBank.rack_potion(idx + 1)
		btn.icon = rtex if rtex != null else SpriteBank.potion(po_id)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.add_theme_constant_override("icon_max_width", 28)
		btn.add_theme_font_size_override("font_size", 10)
		btn.text = "[%d] x%d" % [idx + 1, int(_potions[po_id])]
		btn.tooltip_text = "%s — %s" % [str(pinfo.get("name", po_id)), str(pinfo.get("description", ""))]
		btn.disabled = _finished
		btn.add_theme_stylebox_override("normal", OccultTheme.make_button_style(Color("#191220"), OccultTheme.BORDER_GOLD, 1, 4, 3))
		btn.add_theme_stylebox_override("hover", OccultTheme.make_button_style(Color("#2a1e36"), OccultTheme.BORDER_GOLD_BRIGHT, 1, 4, 3))
		btn.add_theme_stylebox_override("pressed", OccultTheme.make_button_style(Color("#110c16"), OccultTheme.BORDER_GOLD_BRIGHT, 1, 4, 3))
		btn.add_theme_color_override("font_color", Color("#f3dfb1"))
		var p_idx := idx
		btn.pressed.connect(func() -> void:
			_use_potion_index(p_idx)
		)
		_potions_box.add_child(btn)


func _refresh_hud() -> void:
	var secs := int(floor(_delve_time))
	_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]

	var hp := int(_hero.get("hp", 0))
	var mhp := maxi(1, int(_hero.get("max_hp", 1)))
	var p_name := str(_hero.get("pathway", {}).get("name", "Beyonder"))
	_hero_hp_lbl.text = "%s (%s)  ·  HP %d/%d" % [str(_hero.get("username", "Hero")), p_name, hp, mhp]
	_hero_hp_bar.max_value = float(mhp)
	_hero_hp_bar.value = float(hp)
	_dash_bar.max_value = 1.15
	_dash_bar.value = clampf(1.15 - _dash_cd, 0.0, 1.15)
	_hero_stats_lbl.text = "ATK %d · DEF %d · Rng %d · Disarm %d" % [
		int(_hero.get("atk", 0)),
		int(_hero.get("def", 0)),
		int(_hero.get("attack_range", 1)),
		int(_hero.get("disarm_charges", 0)),
	]

	var chp := int(_core.get("hp", 0))
	var cmhp := maxi(1, int(_core.get("max_hp", 1)))
	_core_hp_lbl.text = "Core: %d/%d" % [chp, cmhp]
	_core_ui_bar.max_value = float(cmhp)
	_core_ui_bar.value = float(chp)
	if _core_hp_bar != null:
		_core_hp_bar.max_value = float(cmhp)
		_core_hp_bar.value = float(chp)

	# Update Top-Center Demigod Owner Boss Health Bar
	var dg := _find_demigod_enemy()
	if not dg.is_empty() and int(dg.get("hp", 0)) > 0:
		_boss_name_lbl.text = "DEMIGOD: %s — %s (%d/%d)" % [
			str(dg["name"]).to_upper(),
			"PHASE II" if bool(dg.get("phase2", false)) else "SEQ. 4",
			int(dg["hp"]),
			int(dg["max_hp"]),
		]
		_boss_hp_bar.max_value = float(maxi(1, int(dg["max_hp"])))
		_boss_hp_bar.value = float(int(dg["hp"]))
	else:
		_boss_name_lbl.text = "DEMIGOD SLAIN — SHATTER THE DUNGEON CORE (%d/%d)" % [chp, cmhp]
		_boss_hp_bar.max_value = float(cmhp)
		_boss_hp_bar.value = float(chp)

	if _minimap != null:
		_minimap.queue_redraw()

	if _q_btn_ref != null:
		_q_btn_ref.disabled = _hero_skill_cd > 0.0 or _finished
	if _e_btn_ref != null:
		_e_btn_ref.disabled = _hero_rally_cd > 0.0 or _finished
	if _dash_btn_ref != null:
		_dash_btn_ref.disabled = _dash_cd > 0.0 or _finished

	for eid in _enemy_nodes.keys():
		var e := _find_enemy_by_id(eid)
		if not e.is_empty():
			var b: ProgressBar = _enemy_nodes[eid]["hp_bar"]
			b.max_value = float(maxi(1, int(e["max_hp"])))
			b.value = float(int(e["hp"]))

	for c in _squad_box.get_children():
		c.queue_free()
	for a in _allies:
		var aid := str(a["instance_id"])
		if _ally_nodes.has(aid):
			var ab: ProgressBar = _ally_nodes[aid]["hp_bar"]
			ab.max_value = float(maxi(1, int(a["max_hp"])))
			ab.value = float(int(a["hp"]))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = SpriteBank.army(str(a["unit_id"]))
		ic.custom_minimum_size = Vector2(24, 24)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(ic)
		var uvb := VBoxContainer.new()
		uvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		uvb.add_theme_constant_override("separation", 2)
		row.add_child(uvb)
		var lbl := Label.new()
		var utype := str(a.get("unit_type", "human")).to_upper()
		var is_alive := int(a["hp"]) > 0
		var badge_col := (OccultTheme.CRIMSON_BRIGHT if utype == "MONSTER" else OccultTheme.EMERALD) if is_alive else OccultTheme.TEXT_MUTED
		lbl.text = "%s [%s] (%d/%d)" % [str(a["name"]), utype, int(a["hp"]), int(a["max_hp"])]
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", badge_col)
		uvb.add_child(lbl)
		var pb := _make_styled_hud_bar(badge_col, 5)
		pb.max_value = float(maxi(1, int(a["max_hp"])))
		pb.value = float(int(a["hp"]))
		uvb.add_child(pb)
		_squad_box.add_child(row)


func _append_log(msg: String, col: Color = OccultTheme.TEXT_PARCHMENT) -> void:
	var lbl := Label.new()
	lbl.text = msg
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", col)
	_log_box.add_child(lbl)
	_log_scroll.call_deferred("ensure_control_visible", lbl)


func _record_event(ev_type: String, actor: String, pos: Array, message: String, dmg: int = 0) -> void:
	_replay_log.append({
		"tick": _turn,
		"type": ev_type,
		"actor": actor,
		"position": pos,
		"damage": dmg,
		"attacker_hp": int(_hero.get("hp", 0)),
		"attacker_max_hp": int(_hero.get("max_hp", 1)),
		"core_hp": int(_core.get("hp", 0)),
		"core_max_hp": int(_core.get("max_hp", 1)),
		"message": message,
	})


func _finish_delve(outcome: String) -> void:
	if _finished or _submitting:
		return
	_finished = true
	_submitting = true
	_refresh_hud()
	_record_event(
		"RAID_VICTORY" if outcome == "VICTORY" else "RAID_DEFEAT",
		"ATTACKER",
		[_hero_pos.x, _hero_pos.y],
		"Soul Knight delve concluded: %s." % outcome
	)
	var res := await ApiClient.complete_interactive_raid(_raid_id, outcome, maxi(1, _turn), _replay_log, _used_potions)
	_submitting = false
	await GameState.refresh_player()
	await GameState.load_dungeons()
	await GameState.load_raids()

	if outcome == "VICTORY" and bool(res.get("ok", false)):
		var rew: Dictionary = res["data"].get("rewards_json", {})
		_end_title.text = "SANCTUM CONQUERED · OCCUPIED!"
		_end_body.text = "Ownership transferred to you!\nRewards: +%d Spirit Echoes  ·  +%d Beyonder Characteristics\nLooted Artifacts: %s" % [
			int(rew.get("gold_gained", 0)),
			int(rew.get("characteristics_gained", 0)),
			", ".join(rew.get("looted_artifacts", [])) if not rew.get("looted_artifacts", []).is_empty() else "None",
		]
		_end_rebuild_btn.visible = true
	else:
		_end_title.text = "DELVE FAILED · SANCTUM HELD"
		_end_body.text = "You fell inside the sanctum and retreated. Upgrade your weapon with Madame Daly or brew potions with Old Neil."
		_end_rebuild_btn.visible = false
	_end_overlay.visible = true


func abort_if_active() -> void:
	if not _finished and not _submitting and not _raid_id.is_empty():
		_submitting = true
		await ApiClient.abort_interactive_raid(_raid_id)
		_submitting = false
		_finished = true
		_raid_id = ""
		await GameState.load_dungeons()


func _on_retreat_pressed() -> void:
	if _finished or _submitting or _raid_id.is_empty():
		delve_finished_to_hub.emit()
		return
	_submitting = true
	await ApiClient.abort_interactive_raid(_raid_id)
	_submitting = false
	_finished = true
	await GameState.load_dungeons()
	GameState.notify("Retreated safely — sanctum lock released (PEACEFUL).", "info")
	delve_finished_to_hub.emit()

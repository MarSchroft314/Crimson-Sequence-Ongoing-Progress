extends Control

signal open_advancement_requested
signal open_editor_requested
signal open_world_map_requested

const NpcDialogueScript := preload("res://scripts/ui/npc_dialogue_modal.gd")
const ROOM_W := 20
const ROOM_H := 13
const TILE_PX := 56.0

var _viewport: SubViewport
var _world_root: Node2D
var _fx_layer: Node2D
var _camera: Camera2D
var _hero: LayeredHeroSprite
var _hero_pos: Vector2 = Vector2(10.0 * TILE_PX, 7.5 * TILE_PX)
var _walk_target: Vector2 = Vector2.ZERO
var _has_walk_target: bool = false
var _target_npc_id: String = ""
var _aim_dir: Vector2 = Vector2.RIGHT
var _atk_cd: float = 0.0
var _dash_cd: float = 0.0
var _skill_cd: float = 0.0
var _ult_cd: float = 0.0
var _dash_vel: Vector2 = Vector2.ZERO
var _dash_left: float = 0.0

var _npc_nodes: Dictionary = {}  # npc_id -> {node: Node2D, sprite: Sprite2D, bubble: Label, pos: Vector2, data: Dictionary}
var _torch_sprites: Array[Sprite2D] = []
var _army_sprites: Array[Sprite2D] = []
var _near_throne := false
var _walking_to_throne := false
var _army_holder: Node2D
var _dummy_node: Node2D
var _dummy_sprite: Sprite2D
var _dummy_pos: Vector2 = Vector2(13.5 * TILE_PX, 9.5 * TILE_PX)
var _throne_pos: Vector2 = Vector2(10.0 * TILE_PX, 2.35 * TILE_PX)
var _dummy_hits: int = 0
var _projectiles: Array[Dictionary] = []

var _prompt_pill: PanelContainer
var _prompt_lbl: Label
var _quick_bar: HBoxContainer
var _modal_backdrop: CenterContainer
var _dialogue_modal: PanelContainer
var _nearest_npc_id: String = ""
var _anim_clock: float = 0.0
var _banter_timer: float = 0.0


func _ready() -> void:
	_build_ui()
	GameState.rules_loaded.connect(_on_rules_ready)
	GameState.player_updated.connect(_on_player_updated)
	if not GameState.rules.is_empty():
		_on_rules_ready()
	_on_player_updated()


func _build_ui() -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	add_child(svc)

	_viewport = SubViewport.new()
	_viewport.handle_input_locally = false
	svc.add_child(_viewport)

	_world_root = Node2D.new()
	_viewport.add_child(_world_root)

	_fx_layer = Node2D.new()
	_fx_layer.z_index = 25
	_world_root.add_child(_fx_layer)

	_build_room_tiles()
	_build_training_dummy()

	_army_holder = Node2D.new()
	_army_holder.z_index = 7
	_world_root.add_child(_army_holder)

	_hero = LayeredHeroSprite.new()
	_hero.position = _hero_pos
	_hero.z_index = 10
	_world_root.add_child(_hero)

	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.25, 1.25)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 8.0
	_hero.add_child(_camera)

	# Floating Interact Prompt Pill above Hero
	_prompt_pill = PanelContainer.new()
	_prompt_pill.visible = false
	_prompt_pill.z_index = 28
	_prompt_pill.position = Vector2(-105, -62)
	_prompt_pill.custom_minimum_size = Vector2(210, 26)
	_prompt_pill.add_theme_stylebox_override("panel", OccultTheme.make_hud_glass_style(OccultTheme.BORDER_GOLD_BRIGHT, 5, 6))
	_hero.add_child(_prompt_pill)

	_prompt_lbl = Label.new()
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 12)
	_prompt_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	_prompt_pill.add_child(_prompt_lbl)

	# Top Floating Quick NPC Bar
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 14
	top_bar.offset_top = 8
	top_bar.offset_right = -14
	top_bar.offset_bottom = 56
	top_bar.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("gold", 8))
	add_child(top_bar)

	_quick_bar = HBoxContainer.new()
	_quick_bar.add_theme_constant_override("separation", 6)
	top_bar.add_child(_quick_bar)

	# Bottom Controls Bar (Walking + Soul Knight Hub Combat Test)
	var controls_hint := PanelContainer.new()
	controls_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	controls_hint.offset_left = 14
	controls_hint.offset_top = -54
	controls_hint.offset_right = 880
	controls_hint.offset_bottom = -12
	controls_hint.add_theme_stylebox_override("panel", OccultTheme.make_victorian_panel("velvet", 8))
	add_child(controls_hint)

	var hint_lbl := Label.new()
	hint_lbl.text = "WASD/Click: Move   |   [E]/Click NPC: Talk & Shop   |   [J]/Click Dummy: Attack   |   [Q]/[E]: Pathway VFX   |   [Space]: Dash"
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
	controls_hint.add_child(hint_lbl)

	# Modal Backdrop
	_modal_backdrop = CenterContainer.new()
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.visible = false
	_modal_backdrop.z_index = 35
	add_child(_modal_backdrop)

	_dialogue_modal = PanelContainer.new()
	_dialogue_modal.set_script(NpcDialogueScript)
	_dialogue_modal.closed.connect(func() -> void:
		_modal_backdrop.visible = false
	)
	_dialogue_modal.open_advancement_requested.connect(func() -> void:
		open_advancement_requested.emit()
	)
	_dialogue_modal.open_editor_requested.connect(func() -> void:
		open_editor_requested.emit()
	)
	_dialogue_modal.open_world_map_requested.connect(func() -> void:
		open_world_map_requested.emit()
	)
	_modal_backdrop.add_child(_dialogue_modal)


func _build_room_tiles() -> void:
	_torch_sprites.clear()
	var void_bg := ColorRect.new()
	void_bg.position = Vector2(-TILE_PX * 3, -TILE_PX * 3)
	void_bg.size = Vector2((ROOM_W + 6) * TILE_PX, (ROOM_H + 6) * TILE_PX)
	void_bg.color = Color("#0b0912")
	void_bg.z_index = -2
	void_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_root.add_child(void_bg)

	# Outer North Castle Crenellation Ridge
	for bx in ROOM_W:
		var batt := Sprite2D.new()
		batt.texture = SpriteBank.tile("castle_wall_battlement")
		batt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		batt.centered = false
		batt.position = Vector2(bx * TILE_PX, -TILE_PX * 0.72)
		if batt.texture != null:
			batt.scale = Vector2(TILE_PX / float(batt.texture.get_width()), TILE_PX / float(batt.texture.get_height()))
		batt.z_index = 1
		_world_root.add_child(batt)

	for y in ROOM_H:
		for x in ROOM_W:
			var sp := Sprite2D.new()
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.centered = false
			sp.position = Vector2(x * TILE_PX, y * TILE_PX)
			var tile_tex: Texture2D = null

			if y == 0:
				if x in [4, 7, 12, 15]:
					tile_tex = SpriteBank.tile("castle_wall_window")
					var beam := Sprite2D.new()
					beam.texture = SpriteBank.tile("castle_window_light")
					beam.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					beam.centered = false
					beam.position = Vector2(x * TILE_PX - 6.0, TILE_PX * 0.92)
					if beam.texture != null:
						beam.scale = Vector2((TILE_PX + 12.0) / float(beam.texture.get_width()), (TILE_PX * 2.2) / float(beam.texture.get_height()))
					beam.modulate = Color(1.0, 1.0, 1.0, 0.34)
					beam.z_index = 3
					_world_root.add_child(beam)
				elif x in [2, 9, 10, 17]:
					tile_tex = SpriteBank.tile("castle_wall_banner")
				else:
					tile_tex = SpriteBank.tile("castle_wall_north")
			elif y == ROOM_H - 1 and x in [9, 10]:
				tile_tex = SpriteBank.tile("castle_floor_0")
			elif x == 0 or y == ROOM_H - 1 or x == ROOM_W - 1:
				tile_tex = SpriteBank.tile("castle_wall_battlement")
			elif x >= 8 and x <= 11 and y >= 1 and y <= 3:
				tile_tex = SpriteBank.tile("castle_dais_step")
			elif x == 9 or x == 10:
				tile_tex = SpriteBank.tile("castle_carpet_cross" if y == 6 else "castle_carpet_v")
			elif y == 6 and x >= 3 and x <= 16:
				tile_tex = SpriteBank.tile("castle_carpet_h")
			else:
				tile_tex = SpriteBank.tile("castle_floor_0" if (x + y) % 2 == 0 else "castle_floor_1")

			if tile_tex == null:
				tile_tex = SpriteBank.tile("floor_stone_0")
			sp.texture = tile_tex
			if tile_tex != null:
				sp.scale = Vector2(TILE_PX / float(tile_tex.get_width()), TILE_PX / float(tile_tex.get_height()))
			sp.z_index = 1
			_world_root.add_child(sp)

			if y == 0 and x in [3, 6, 8, 11, 13, 16]:
				var tsp := Sprite2D.new()
				tsp.texture = SpriteBank.tile_sheet("wall_torch")
				tsp.hframes = 4
				tsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				tsp.position = Vector2(x * TILE_PX + TILE_PX * 0.5, TILE_PX * 0.65)
				tsp.scale = Vector2(1.4, 1.4)
				tsp.z_index = 4
				_world_root.add_child(tsp)
				_torch_sprites.append(tsp)

				var glow := ColorRect.new()
				glow.position = Vector2(x * TILE_PX - 12.0, TILE_PX * 0.65)
				glow.size = Vector2(TILE_PX + 24.0, TILE_PX + 16.0)
				glow.color = Color(0.95, 0.62, 0.16, 0.08)
				glow.z_index = 2
				glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_world_root.add_child(glow)

	# South Castle Portcullis Gate
	var gate_tex := SpriteBank.tile("castle_gate")
	if gate_tex != null:
		var gate := Sprite2D.new()
		gate.texture = gate_tex
		gate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		gate.position = Vector2(10.0 * TILE_PX, (ROOM_H - 0.52) * TILE_PX)
		gate.scale = Vector2((TILE_PX * 2.05) / float(gate_tex.get_width()), (TILE_PX * 1.1) / float(gate_tex.get_height()))
		gate.z_index = 4
		_world_root.add_child(gate)

	# Nave Pillars
	var pil_tex := SpriteBank.tile("castle_pillar")
	if pil_tex != null:
		for pcell in [[5, 4], [14, 4], [5, 8], [14, 8], [7, 2], [12, 2]]:
			var pil := Sprite2D.new()
			pil.texture = pil_tex
			pil.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			pil.position = Vector2((float(pcell[0]) + 0.5) * TILE_PX, (float(pcell[1]) + 0.38) * TILE_PX)
			pil.scale = Vector2((TILE_PX * 0.85) / float(pil_tex.get_width()), (TILE_PX * 1.35) / float(pil_tex.get_height()))
			pil.z_index = 5
			_world_root.add_child(pil)

	# 4 Animated Iron Braziers flanking Throne Dais & Gate
	var braz_tex := SpriteBank.tile_sheet("castle_brazier")
	if braz_tex != null:
		for bpos in [
			Vector2(7.6 * TILE_PX, 2.25 * TILE_PX),
			Vector2(12.4 * TILE_PX, 2.25 * TILE_PX),
			Vector2(8.3 * TILE_PX, 11.4 * TILE_PX),
			Vector2(11.7 * TILE_PX, 11.4 * TILE_PX),
		]:
			var bglow := ColorRect.new()
			bglow.position = bpos - Vector2(36.0, 26.0)
			bglow.size = Vector2(72.0, 56.0)
			bglow.color = Color(0.98, 0.58, 0.16, 0.12)
			bglow.z_index = 3
			bglow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_world_root.add_child(bglow)

			var bsp := Sprite2D.new()
			bsp.texture = braz_tex
			bsp.hframes = 4
			bsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			bsp.position = bpos
			bsp.scale = Vector2(1.45, 1.45)
			bsp.z_index = 6
			_world_root.add_child(bsp)
			_torch_sprites.append(bsp)

	# Sovereign's Royal Throne on North Dais
	var throne := Sprite2D.new()
	throne.texture = SpriteBank.tile("castle_throne")
	throne.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	throne.position = _throne_pos
	throne.scale = Vector2(1.55, 1.55)
	throne.z_index = 6
	_world_root.add_child(throne)

	var tlbl := Label.new()
	tlbl.text = "SOVEREIGN'S THRONE\n[E / Click: Sanctum Editor]"
	tlbl.position = Vector2(_throne_pos.x - 105.0, _throne_pos.y - 68.0)
	tlbl.custom_minimum_size = Vector2(210, 28)
	tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tlbl.add_theme_font_size_override("font_size", 10)
	tlbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	tlbl.add_theme_color_override("font_outline_color", Color.BLACK)
	tlbl.add_theme_constant_override("outline_size", 3)
	tlbl.z_index = 9
	_world_root.add_child(tlbl)


func _build_training_dummy() -> void:
	_dummy_node = Node2D.new()
	_dummy_node.position = _dummy_pos
	_dummy_node.z_index = 8
	_world_root.add_child(_dummy_node)

	_dummy_sprite = Sprite2D.new()
	_dummy_sprite.texture = SpriteBank.tile("training_dummy")
	_dummy_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dummy_sprite.scale = Vector2(1.3, 1.3)
	_dummy_node.add_child(_dummy_sprite)

	var dlbl := Label.new()
	dlbl.text = "Sparring Dummy\n[Click / J / Q]"
	dlbl.position = Vector2(-60, -48)
	dlbl.custom_minimum_size = Vector2(120, 26)
	dlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dlbl.add_theme_font_size_override("font_size", 10)
	dlbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	dlbl.add_theme_color_override("font_outline_color", Color.BLACK)
	dlbl.add_theme_constant_override("outline_size", 3)
	_dummy_node.add_child(dlbl)


func _on_rules_ready() -> void:
	_rebuild_npcs()
	_rebuild_hub_army()


func _on_player_updated() -> void:
	_sync_hero_appearance()
	_rebuild_hub_army()


func _rebuild_npcs() -> void:
	for k in _npc_nodes.keys():
		var nd: Node = _npc_nodes[k]["node"]
		nd.queue_free()
	_npc_nodes.clear()
	for c in _quick_bar.get_children():
		c.queue_free()

	var q_lbl := Label.new()
	q_lbl.text = "NPCs:"
	q_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	_quick_bar.add_child(q_lbl)

	var npcs: Dictionary = GameState.rules.get("npcs", {})
	for nid in npcs.keys():
		var n: Dictionary = npcs[nid]
		var hp_arr: Array = n.get("hub_pos", [5, 5])
		var wp := Vector2(float(hp_arr[0]) * TILE_PX + TILE_PX * 0.5, float(hp_arr[1]) * TILE_PX + TILE_PX * 0.5)

		var holder := Node2D.new()
		holder.position = wp
		holder.z_index = 8
		_world_root.add_child(holder)

		var sp := Sprite2D.new()
		var ntex := SpriteBank.npc_sheet(str(nid))
		sp.texture = ntex
		sp.hframes = 4 if (ntex != null and ntex.get_width() >= 128) else 1
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.scale = Vector2(1.42, 1.42)
		holder.add_child(sp)

		var name_tag := Label.new()
		name_tag.text = str(n.get("name", nid))
		name_tag.position = Vector2(-64, -44)
		name_tag.custom_minimum_size = Vector2(128, 18)
		name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_tag.add_theme_font_size_override("font_size", 11)
		name_tag.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
		name_tag.add_theme_color_override("font_outline_color", Color.BLACK)
		name_tag.add_theme_constant_override("outline_size", 3)
		holder.add_child(name_tag)

		var sub_tag := Label.new()
		sub_tag.text = str(n.get("station", ""))
		sub_tag.position = Vector2(-74, 24)
		sub_tag.custom_minimum_size = Vector2(148, 16)
		sub_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_tag.add_theme_font_size_override("font_size", 10)
		sub_tag.add_theme_color_override("font_color", OccultTheme.TEXT_PARCHMENT)
		sub_tag.add_theme_color_override("font_outline_color", Color.BLACK)
		sub_tag.add_theme_constant_override("outline_size", 3)
		holder.add_child(sub_tag)

		var bubble := Label.new()
		bubble.visible = false
		bubble.position = Vector2(-80, -64)
		bubble.custom_minimum_size = Vector2(160, 18)
		bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bubble.add_theme_font_size_override("font_size", 10)
		bubble.add_theme_color_override("font_color", Color("#fef3c7"))
		bubble.add_theme_color_override("font_outline_color", Color.BLACK)
		bubble.add_theme_constant_override("outline_size", 3)
		holder.add_child(bubble)

		_npc_nodes[str(nid)] = {
			"node": holder,
			"sprite": sp,
			"bubble": bubble,
			"pos": wp,
			"data": n,
		}

		var q_btn := Button.new()
		q_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q_btn.custom_minimum_size = Vector2(0, 34)
		q_btn.clip_text = true
		q_btn.icon = SpriteBank.portrait(str(nid))
		q_btn.expand_icon = true
		q_btn.add_theme_constant_override("icon_max_width", 22)
		q_btn.add_theme_font_size_override("font_size", 11)
		q_btn.text = str(n.get("name", nid))
		q_btn.pressed.connect(func() -> void:
			_open_npc_modal(str(nid))
		)
		_quick_bar.add_child(q_btn)


func _rebuild_hub_army() -> void:
	if _army_holder == null:
		return
	for c in _army_holder.get_children():
		c.queue_free()
	_army_sprites.clear()
	var guard_slots: Array[Vector2] = [
		Vector2(8.0 * TILE_PX, 4.65 * TILE_PX),
		Vector2(12.0 * TILE_PX, 4.65 * TILE_PX),
		Vector2(7.35 * TILE_PX, 5.55 * TILE_PX),
		Vector2(12.65 * TILE_PX, 5.55 * TILE_PX),
	]
	var roster := GameState.army_roster()
	for i in roster.size():
		var uid := str(roster[i])
		var uinfo := GameState.army_unit_info(uid)
		var utype := str(uinfo.get("unit_type", "human")).to_upper()
		var pos := guard_slots[i] if i < guard_slots.size() else Vector2((8.0 + float(i) * 1.3) * TILE_PX, 4.8 * TILE_PX)

		var holder := Node2D.new()
		holder.position = pos
		_army_holder.add_child(holder)

		var sp := Sprite2D.new()
		var tex := SpriteBank.army_sheet(uid)
		sp.texture = tex
		sp.hframes = 4 if (tex != null and tex.get_width() >= 128) else 1
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var scl := 0.94 if (tex != null and tex.get_height() >= 64) else 1.25
		sp.scale = Vector2(scl, scl)
		sp.flip_h = pos.x > _throne_pos.x
		holder.add_child(sp)
		_army_sprites.append(sp)

		var badge := Label.new()
		badge.text = "%s [%s]" % [str(uinfo.get("name", uid)), utype]
		badge.position = Vector2(-58.0, 20.0)
		badge.custom_minimum_size = Vector2(116, 16)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 9)
		badge.add_theme_color_override("font_color", OccultTheme.CRIMSON_BRIGHT if utype == "MONSTER" else OccultTheme.EMERALD)
		badge.add_theme_color_override("font_outline_color", Color.BLACK)
		badge.add_theme_constant_override("outline_size", 3)
		holder.add_child(badge)


func _sync_hero_appearance() -> void:
	if _hero == null or GameState.current_player.is_empty():
		return
	var pid := str(GameState.current_player.get("pathway_id", "crimson_vanguard"))
	var app_cfg: Dictionary = GameState.current_player.get("appearance_json", {})
	_hero.configure(pid, app_cfg, 1.45)


func _open_npc_modal(npc_id: String) -> void:
	_modal_backdrop.visible = true
	_dialogue_modal.open_for_npc(npc_id)


func _gui_input(event: InputEvent) -> void:
	if not visible or _modal_backdrop.visible:
		return
	if event is InputEventMouseButton and event.pressed:
		var world_click := _screen_to_world(event.position)
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_trigger_hub_dash(world_click - _hero_pos)
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			for nid in _npc_nodes.keys():
				var npc_pos: Vector2 = _npc_nodes[nid]["pos"]
				if world_click.distance_to(npc_pos) <= 40.0:
					_target_npc_id = str(nid)
					_walking_to_throne = false
					_walk_target = npc_pos + Vector2(0, 36.0)
					_has_walk_target = true
					return
			if world_click.distance_to(_throne_pos) <= 48.0:
				_target_npc_id = ""
				_walking_to_throne = true
				_walk_target = _throne_pos + Vector2(0, 52.0)
				_has_walk_target = true
				return
			if world_click.distance_to(_dummy_pos) <= 56.0:
				_aim_dir = (world_click - _hero_pos).normalized()
				_hub_attack(_aim_dir)
				return
			_target_npc_id = ""
			_walking_to_throne = false
			_walk_target = _clamp_room(world_click)
			_has_walk_target = true


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	var vp_size := size
	var zoom := _camera.zoom
	var cam_center := _camera.get_screen_center_position()
	return cam_center + (screen_pos - vp_size * 0.5) / zoom


func _clamp_room(pos: Vector2) -> Vector2:
	var min_x := TILE_PX + 20.0
	var min_y := TILE_PX + 18.0
	var max_x := (ROOM_W - 1) * TILE_PX - 20.0
	var max_y := (ROOM_H - 1) * TILE_PX - 24.0
	return Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _modal_backdrop.visible:
		if event.is_action_pressed("ui_cancel"):
			_dialogue_modal.close_modal()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			if not _nearest_npc_id.is_empty():
				_open_npc_modal(_nearest_npc_id)
			elif _near_throne:
				open_editor_requested.emit()
			else:
				_hub_ultimate()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_J:
			_hub_attack(_aim_dir)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Q:
			_hub_skill()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE:
			if not _nearest_npc_id.is_empty():
				_open_npc_modal(_nearest_npc_id)
			else:
				_trigger_hub_dash(_aim_dir)
			get_viewport().set_input_as_handled()


func _hub_attack(dir: Vector2) -> int:
	if _atk_cd > 0.0:
		return 0
	_atk_cd = 0.28
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	_hero.play_attack(d)
	var wpn := str(GameState.current_player.get("equipped_gear_json", {}).get("weapon", "silver_cane_sword"))
	if wpn.contains("revolver"):
		PixelVfx.spawn(_fx_layer, "muzzle_flash", 3, _hero_pos + d * 26.0, d.angle(), 1.3, 20.0, 26)
		var bsp := Sprite2D.new()
		var btex := SpriteBank.vfx_sheet("bullet_silver")
		bsp.texture = btex
		bsp.hframes = 4
		bsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bsp.position = _hero_pos + d * 22.0
		bsp.rotation = d.angle()
		bsp.scale = Vector2(1.4, 1.4)
		_fx_layer.add_child(bsp)
		_projectiles.append({"node": bsp, "pos": bsp.position, "vel": d * 540.0, "life": 0.9})
		return 0
	var pid := str(GameState.current_player.get("pathway_id", "crimson_vanguard"))
	var slash_name := "anime_cinder_cleave" if wpn.contains("halberd") else "anime_slash_silver"
	PixelVfx.spawn(_fx_layer, slash_name, 5, _hero_pos + d * 36.0, d.angle(), 0.65, 22.0, 26, true, OccultTheme.pathway_color(pid))
	if _hero_pos.distance_to(_dummy_pos) <= 98.0:
		return _hit_training_dummy(24)
	return 0


func _hub_skill() -> void:
	if _skill_cd > 0.0:
		return
	_skill_cd = 1.6
	var pid := str(GameState.current_player.get("pathway_id", "crimson_vanguard"))
	var seq := int(GameState.current_player.get("sequence_level", 9))
	var seq_info := GameState.sequence_info(pid, seq)
	var abs_list: Array = seq_info.get("abilities", [])
	var vfx_spec: Dictionary = {}
	var skill_label := "Pathway Skill"
	if not abs_list.is_empty():
		var ab: Dictionary = abs_list[0]
		skill_label = str(ab.get("name", skill_label))
		vfx_spec = ab.get("vfx", {})
	var origin := _hero_pos + _aim_dir * 42.0
	if not vfx_spec.is_empty():
		PathwayAbilityVfx.spawn_ability(_fx_layer, vfx_spec, origin, _aim_dir, 0.95, 27)
	else:
		PixelVfx.spawn(_fx_layer, "anime_mirror_abyss", 5, origin, _aim_dir.angle(), 0.72, 18.0, 27, true, OccultTheme.pathway_color(pid))
	FloatingCombatText.spawn(_fx_layer, _hero_pos + Vector2(0, -30), skill_label, OccultTheme.pathway_color(pid), false)
	if origin.distance_to(_dummy_pos) <= 135.0 or _hero_pos.distance_to(_dummy_pos) <= 145.0:
		_hit_training_dummy(54)


func _hub_ultimate() -> void:
	if _ult_cd > 0.0:
		return
	_ult_cd = 2.4
	var pid := str(GameState.current_player.get("pathway_id", "crimson_vanguard"))
	var p_data: Dictionary = GameState.rules.get("pathways", {}).get(pid, {})
	var ult: Variant = p_data.get("ultimate_ability", {})
	var ult_dict: Dictionary = ult if ult is Dictionary else {}
	var ult_label := str(ult_dict.get("name", "Sequence Ultimate"))
	var vfx_spec: Dictionary = ult_dict.get("vfx", {})
	var origin := _hero_pos + _aim_dir * 46.0
	if not vfx_spec.is_empty():
		PathwayAbilityVfx.spawn_ability(_fx_layer, vfx_spec, origin, _aim_dir, 1.15, 28)
	else:
		PixelVfx.spawn(_fx_layer, "anime_cinder_cleave", 5, origin, _aim_dir.angle(), 0.9, 18.0, 28, true, OccultTheme.pathway_color(pid))
	FloatingCombatText.spawn(_fx_layer, _hero_pos + Vector2(0, -34), ult_label, OccultTheme.pathway_color(pid), true)
	if origin.distance_to(_dummy_pos) <= 165.0 or _hero_pos.distance_to(_dummy_pos) <= 170.0:
		_hit_training_dummy(82)


func _trigger_hub_dash(dir: Vector2) -> void:
	if _dash_cd > 0.0:
		return
	_dash_cd = 0.85
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	_dash_vel = d * 520.0
	_dash_left = 0.14
	PixelVfx.spawn(_fx_layer, "fx_dash_dust", 4, _hero_pos + Vector2(0, 10), d.angle(), 1.3, 18.0, 24)


func _hit_training_dummy(dmg: int) -> int:
	_dummy_hits += 1
	PixelVfx.spawn(_fx_layer, "fx_hit_spark", 4, _dummy_pos + Vector2(0, -4), 0.0, 1.3, 22.0, 28)
	var tw := _dummy_sprite.create_tween()
	_dummy_sprite.modulate = Color(1.9, 0.7, 0.7)
	tw.tween_property(_dummy_sprite, "rotation", 0.22 if (_dummy_hits % 2 == 0) else -0.22, 0.06)
	tw.tween_property(_dummy_sprite, "rotation", 0.0, 0.14).set_trans(Tween.TRANS_ELASTIC)
	tw.parallel().tween_property(_dummy_sprite, "modulate", Color.WHITE, 0.16)
	FloatingCombatText.spawn(_fx_layer, _dummy_pos + Vector2(0, -24), "-%d TEST!" % dmg, OccultTheme.BORDER_GOLD_BRIGHT, dmg >= 40)
	return dmg


func _process(delta: float) -> void:
	if not visible:
		return

	_anim_clock += delta
	_atk_cd = maxf(0.0, _atk_cd - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_skill_cd = maxf(0.0, _skill_cd - delta)
	_ult_cd = maxf(0.0, _ult_cd - delta)

	# Animate Torches, NPCs, & Barracks Army Squad
	var anim_f := int(floor(_anim_clock * 4.5)) % 4
	for ts in _torch_sprites:
		ts.frame = anim_f
	for idx in _army_sprites.size():
		if _army_sprites[idx].hframes >= 4:
			_army_sprites[idx].frame = (anim_f + idx) % 4
	for nid in _npc_nodes.keys():
		var nd: Dictionary = _npc_nodes[nid]
		var nsp: Sprite2D = nd["sprite"]
		if nsp.hframes >= 4:
			nsp.frame = anim_f
		var npos: Vector2 = nd["pos"]
		if _hero_pos.distance_to(npos) < 120.0:
			nsp.flip_h = (_hero_pos.x < npos.x)

	# Ambient NPC Banter Bubbles
	_banter_timer += delta
	if _banter_timer >= 4.2:
		_banter_timer = 0.0
		var keys := _npc_nodes.keys()
		if not keys.is_empty():
			for k in keys:
				_npc_nodes[k]["bubble"].visible = false
			var pick := str(keys[int(_anim_clock) % keys.size()])
			var lines := ["*brews crimson tonic*", "*checks squad rosters*", "*polishes spirit pistol*", "*inspects sealed relics*", "*traces Backlund map*", "*whispers with spirits*"]
			var b: Label = _npc_nodes[pick]["bubble"]
			b.text = lines[int(_anim_clock * 7.0) % lines.size()]
			b.visible = true

	# Hub Training Projectiles
	for i in range(_projectiles.size() - 1, -1, -1):
		var pr: Dictionary = _projectiles[i]
		pr["life"] = float(pr["life"]) - delta
		var np: Vector2 = pr["pos"] + pr["vel"] * delta
		pr["pos"] = np
		var nd: Sprite2D = pr["node"]
		nd.position = np
		nd.frame = anim_f
		var hit := np.distance_to(_dummy_pos) <= 32.0
		if hit:
			_hit_training_dummy(34)
		if hit or float(pr["life"]) <= 0.0 or np.x < TILE_PX or np.x > (ROOM_W - 1) * TILE_PX:
			nd.queue_free()
			_projectiles.remove_at(i)

	if _modal_backdrop.visible:
		_hero.set_moving(false)
		return

	# Update Mouse Aim
	var mouse_world := _screen_to_world(get_local_mouse_position())
	if mouse_world.distance_squared_to(_hero_pos) > 16.0:
		_aim_dir = (mouse_world - _hero_pos).normalized()
		_hero.set_aim_dir(_aim_dir)

	# Hero Movement + Dash
	var moving := false
	if _dash_left > 0.0:
		_dash_left -= delta
		_hero_pos = _clamp_room(_hero_pos + _dash_vel * delta)
		moving = true
	else:
		var move_dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move_dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move_dir.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move_dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move_dir.x += 1.0

		var speed := 225.0
		if move_dir.length_squared() > 0.01:
			_has_walk_target = false
			_target_npc_id = ""
			_walking_to_throne = false
			_hero_pos = _clamp_room(_hero_pos + move_dir.normalized() * speed * delta)
			moving = true
		elif _has_walk_target:
			var diff := _walk_target - _hero_pos
			if diff.length() <= 6.0:
				_hero_pos = _walk_target
				_has_walk_target = false
				if not _target_npc_id.is_empty():
					var clicked := _target_npc_id
					_target_npc_id = ""
					_open_npc_modal(clicked)
				elif _walking_to_throne:
					_walking_to_throne = false
					open_editor_requested.emit()
			else:
				_hero_pos = _clamp_room(_hero_pos + diff.normalized() * speed * delta)
				moving = true

	_hero.position = _hero_pos
	_hero.set_moving(moving)

	# Find nearest NPC within talk radius, or Sovereign's Throne
	var best_id := ""
	var best_dist := 86.0
	for nid in _npc_nodes.keys():
		var dist := _hero_pos.distance_to(_npc_nodes[nid]["pos"])
		if dist < best_dist:
			best_dist = dist
			best_id = str(nid)
	_nearest_npc_id = best_id
	_near_throne = best_id.is_empty() and _hero_pos.distance_to(_throne_pos) <= 92.0
	if not best_id.is_empty():
		var npc_name := str(_npc_nodes[best_id]["data"].get("name", best_id))
		_prompt_lbl.text = "[E] Talk to %s" % npc_name
		_prompt_pill.visible = true
	elif _near_throne:
		_prompt_lbl.text = "[E] Sovereign's Throne (Sanctum Editor)"
		_prompt_pill.visible = true
	else:
		_prompt_pill.visible = false

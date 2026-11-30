class_name LayeredHeroSprite
extends Node2D

var _body: Sprite2D
var _hat: Sprite2D
var _weapon_pivot: Node2D
var _weapon: Sprite2D

var _weapon_id: String = "silver_cane_sword"
var _anim_t: float = 0.0
var _moving: bool = false
var _standalone_64: bool = false
var _has_attack_frame: bool = false
var _attack_pose_t: float = 0.0
var _attack_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	_body = Sprite2D.new()
	_body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_body)

	_hat = Sprite2D.new()
	_hat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_hat)

	_weapon_pivot = Node2D.new()
	_weapon_pivot.position = Vector2(0, 6)
	_weapon_pivot.z_index = 2
	add_child(_weapon_pivot)

	_weapon = Sprite2D.new()
	_weapon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_weapon.offset = Vector2(9, 0)
	_weapon_pivot.add_child(_weapon)


func configure(pathway_id: String, appearance: Dictionary, scale_px: float = 1.45) -> void:
	if _body == null:
		return
	var coat_key := str(appearance.get("coat", "crimson"))
	var hat_key := str(appearance.get("hat", "top_hat"))
	_weapon_id = str(appearance.get("weapon", "silver_cane_sword"))
	_has_attack_frame = false
	_attack_pose_t = 0.0

	var btex: Texture2D = null
	if pathway_id == "veil_of_mirrors" or (coat_key == "crimson" and hat_key == "top_hat" and not _weapon_id.contains("halberd") and not _weapon_id.contains("revolver")):
		btex = SpriteBank.hero_preset_sheet("klein")
		if btex != null:
			_has_attack_frame = true
	elif pathway_id == "storm_sovereign" or (coat_key == "midnight" and hat_key == "tricorne"):
		btex = SpriteBank.hero_preset_sheet("alger")
		if btex != null:
			_has_attack_frame = true
	if btex == null:
		btex = SpriteBank.hero_sheet(pathway_id, coat_key)
	_body.texture = btex
	_body.hframes = 4 if (btex != null and btex.get_width() >= 128) else 1
	_body.frame = 0
	_body.modulate = Color.WHITE

	_standalone_64 = (btex != null and btex.get_height() >= 60)
	if _standalone_64:
		_body.scale = Vector2(0.84, 0.84)
		_hat.visible = false
	else:
		_body.scale = Vector2.ONE
		var htex := SpriteBank.hat_sheet(hat_key)
		_hat.texture = htex
		_hat.hframes = 4 if (htex != null and htex.get_width() >= 128) else 1
		_hat.frame = 0
		_hat.visible = true

	_weapon.texture = SpriteBank.hero_weapon(_weapon_id)
	_weapon.visible = not _has_attack_frame
	_weapon.modulate.a = 0.88 if _standalone_64 else 1.0
	scale = Vector2(scale_px, scale_px)


func set_moving(moving: bool) -> void:
	_moving = moving


func set_aim_dir(dir: Vector2) -> void:
	if _body == null:
		return
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var face_left := d.x < -0.05
	_body.flip_h = face_left
	_hat.flip_h = face_left
	_weapon_pivot.position = Vector2(-5.0 if face_left else 5.0, 6.0)
	_weapon_pivot.rotation = d.angle()
	_weapon.flip_v = face_left


func play_attack(dir: Vector2) -> void:
	set_aim_dir(dir)
	if _has_attack_frame and _body != null:
		_attack_pose_t = 0.24
		_body.frame = 3
		return
	if _weapon == null:
		return
	if _attack_tween != null and _attack_tween.is_running():
		_attack_tween.kill()
	_attack_tween = create_tween()
	var is_gun := _weapon_id.contains("revolver") or _weapon_id.contains("rifle")
	if is_gun:
		var recoil := -dir.normalized() * 5.0
		var base_p := _weapon_pivot.position
		_weapon_pivot.position = base_p + recoil
		_weapon.rotation = -0.35 if dir.x >= 0.0 else 0.35
		_attack_tween.set_parallel(true)
		_attack_tween.tween_property(_weapon_pivot, "position", base_p, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_attack_tween.tween_property(_weapon, "rotation", 0.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		var sign_s := -1.0 if dir.x >= 0.0 else 1.0
		_weapon.rotation = sign_s * 1.35
		_attack_tween.tween_property(_weapon, "rotation", -sign_s * 1.45, 0.11).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_attack_tween.tween_property(_weapon, "rotation", 0.0, 0.12)


func play_hit_flash() -> void:
	if _flash_tween != null and _flash_tween.is_running():
		_flash_tween.kill()
	modulate = Color(2.0, 0.45, 0.45, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.16)


func _process(delta: float) -> void:
	if _body == null:
		return
	if _has_attack_frame and _attack_pose_t > 0.0:
		_attack_pose_t = maxf(0.0, _attack_pose_t - delta)
		_body.frame = 3
		return
	var fps := 10.5 if _moving else 4.2
	_anim_t += delta * fps
	if _has_attack_frame and _body.hframes >= 4:
		_body.frame = (int(floor(_anim_t)) % 3) if _moving else 0
		return
	var f := int(floor(_anim_t)) % 4
	if _body.hframes >= 4:
		_body.frame = f
	if not _standalone_64 and _hat.hframes >= 4:
		_hat.frame = f

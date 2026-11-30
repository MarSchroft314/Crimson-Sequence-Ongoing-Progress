class_name PixelVfx
extends Sprite2D

var _total_frames: int = 4
var _fps: float = 18.0
var _elapsed: float = 0.0


static func spawn(
	parent: Node,
	vfx_name: String,
	frame_count: int,
	pos: Vector2,
	rot: float = 0.0,
	scl: float = 1.0,
	fps: float = 18.0,
	z: int = 26,
	additive: bool = false,
	tint: Color = Color.WHITE
) -> PixelVfx:
	if parent == null:
		return null
	var vfx := PixelVfx.new()
	vfx.setup(vfx_name, frame_count, pos, rot, scl, fps, z, additive, tint)
	parent.add_child(vfx)
	return vfx


func setup(
	vfx_name: String,
	frame_count: int,
	pos: Vector2,
	rot: float = 0.0,
	scl: float = 1.0,
	fps: float = 18.0,
	z: int = 26,
	additive: bool = false,
	tint: Color = Color.WHITE
) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var p := "res://assets/sprites/vfx/%s_sheet.png" % vfx_name
	var t: Texture2D = load(p) as Texture2D if ResourceLoader.exists(p) else null
	if t == null:
		queue_free()
		return
	texture = t
	_total_frames = maxi(1, frame_count)
	hframes = _total_frames
	vframes = 1
	frame = 0
	position = pos
	rotation = rot
	scale = Vector2(scl, scl)
	modulate = tint
	_fps = maxf(6.0, fps)
	z_index = z
	if additive:
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = cmat


func _process(delta: float) -> void:
	_elapsed += delta
	var f := int(floor(_elapsed * _fps))
	if f >= _total_frames:
		queue_free()
		return
	frame = f

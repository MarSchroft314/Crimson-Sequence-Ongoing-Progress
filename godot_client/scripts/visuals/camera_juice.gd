class_name CameraJuice
extends Node

@export var decay: float = 2.1
@export var max_offset: Vector2 = Vector2(12.0, 9.0)
@export var strength: float = 1.0

var target_control: Control
var base_position: Vector2 = Vector2.ZERO
var trauma: float = 0.0
var _t: float = 0.0


func bind_target(ctrl: Control) -> void:
	target_control = ctrl
	base_position = ctrl.position


func add_trauma(amount: float) -> void:
	if GameState.reduce_shake:
		return
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if target_control == null:
		return
	if trauma <= 0.0:
		if target_control.position != base_position:
			target_control.position = base_position
		return
	trauma = maxf(trauma - decay * delta, 0.0)
	var shake := trauma * trauma * strength
	_t += delta * 34.0
	target_control.position = base_position + Vector2(
		max_offset.x * shake * sin(_t * 1.7),
		max_offset.y * shake * sin(_t * 2.3)
	)
	if trauma == 0.0:
		target_control.position = base_position

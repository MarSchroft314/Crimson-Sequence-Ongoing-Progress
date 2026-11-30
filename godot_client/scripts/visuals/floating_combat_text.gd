class_name FloatingCombatText
extends Label


static func spawn(
	parent: Node,
	pos: Vector2,
	text_value: String,
	col: Color,
	is_big: bool = false
) -> void:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.position = pos - Vector2(36.0, 12.0)
	lbl.custom_minimum_size = Vector2(72.0, 24.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.z_index = 25
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_font_size_override("font_size", 19 if is_big else 14)
	lbl.pivot_offset = Vector2(36.0, 12.0)
	lbl.scale = Vector2(1.35, 0.72) if is_big else Vector2(1.2, 0.85)
	parent.add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "position:y", lbl.position.y - 34.0, 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.78).set_delay(0.18)
	tw.set_parallel(false)
	tw.tween_callback(lbl.queue_free)

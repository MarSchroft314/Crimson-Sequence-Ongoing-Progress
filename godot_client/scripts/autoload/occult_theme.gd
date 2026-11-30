extends Node

const BG_OBSIDIAN := Color("#0b0a0e")
const BG_SURFACE := Color("#141219")
const BG_ELEVATED := Color("#1d1a24")
const BG_TILE := Color("#16131c")
const BG_WALL := Color("#2c2735")

const BORDER_GOLD := Color("#b89347")
const BORDER_GOLD_BRIGHT := Color("#d8b467")
const BORDER_GOLD_DIM := Color(0.722, 0.576, 0.278, 0.36)

const TEXT_PARCHMENT := Color("#e6dcc8")
const TEXT_ASH := Color("#9a8f7d")
const TEXT_MUTED := Color("#6b6256")

const CRIMSON := Color("#b91c1c")
const CRIMSON_BRIGHT := Color("#ef4444")
const CRIMSON_DARK := Color("#3f0d12")
const EMERALD := Color("#10b981")
const AMBER := Color("#d97706")
const INDIGO := Color("#6366f1")
const VIOLET := Color("#a78bfa")

var app_theme: Theme


func _ready() -> void:
	app_theme = _build_theme()


func make_card_style(
	border_col: Color = BORDER_GOLD_DIM,
	bg_col: Color = BG_SURFACE,
	border_w: int = 1,
	pad: int = 14,
	radius: int = 6
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


func make_hud_glass_style(
	border_col: Color = BORDER_GOLD,
	pad: int = 10,
	radius: int = 8
) -> StyleBoxFlat:
	var sb := make_card_style(border_col, Color(0.05, 0.04, 0.08, 0.88), 2, pad, radius)
	sb.shadow_size = 7
	return sb


func make_victorian_panel(kind: String = "gold", pad: int = 14) -> StyleBox:
	var t := SpriteBank.ui("victorian_frame_%s" % kind)
	if t == null:
		return make_card_style(
			BORDER_GOLD_BRIGHT if kind == "gold" else (CRIMSON_BRIGHT if kind == "velvet" else AMBER),
			Color("#1e1217") if kind == "velvet" else (Color("#1d1713") if kind == "parchment" else BG_SURFACE),
			2,
			pad,
			6
		)
	var st := StyleBoxTexture.new()
	st.texture = t
	st.set_texture_margin_all(42.0)
	var p := maxi(20, pad)
	st.content_margin_left = p
	st.content_margin_right = p
	st.content_margin_top = p
	st.content_margin_bottom = p
	return st


func make_header_banner_style(pad_x: int = 20, pad_y: int = 10) -> StyleBox:
	var t := SpriteBank.ui("victorian_header_banner")
	if t == null:
		return make_card_style(BORDER_GOLD_BRIGHT, Color("#200d14"), 2, pad_y, 8)
	var st := StyleBoxTexture.new()
	st.texture = t
	st.texture_margin_left = 84.0
	st.texture_margin_right = 84.0
	st.texture_margin_top = 18.0
	st.texture_margin_bottom = 18.0
	st.content_margin_left = maxi(46, pad_x)
	st.content_margin_right = maxi(46, pad_x)
	st.content_margin_top = maxi(12, pad_y)
	st.content_margin_bottom = maxi(12, pad_y)
	return st


func make_unit_card_style(pad: int = 10) -> StyleBox:
	var t := SpriteBank.ui("unit_card_parchment")
	if t == null:
		return make_victorian_panel("parchment", pad)
	var st := StyleBoxTexture.new()
	st.texture = t
	st.set_texture_margin_all(22.0)
	var p := maxi(10, pad)
	st.content_margin_left = p
	st.content_margin_right = p
	st.content_margin_top = p
	st.content_margin_bottom = p
	return st


func make_nameplate_style() -> StyleBox:
	var t := SpriteBank.ui("nameplate_banner")
	if t == null:
		return make_header_banner_style(20, 8)
	var st := StyleBoxTexture.new()
	st.texture = t
	st.texture_margin_left = 44.0
	st.texture_margin_right = 44.0
	st.texture_margin_top = 10.0
	st.texture_margin_bottom = 10.0
	st.content_margin_left = 28
	st.content_margin_right = 28
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	return st


func style_crimson_cta_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(Color("#541219"), BORDER_GOLD_BRIGHT, 2, 16, 9))
	btn.add_theme_stylebox_override("hover", make_button_style(Color("#781822"), Color("#fde68a"), 2, 16, 9))
	btn.add_theme_stylebox_override("pressed", make_button_style(Color("#380a0f"), CRIMSON_BRIGHT, 2, 16, 9))
	btn.add_theme_color_override("font_color", Color("#fef3c7"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


func make_button_style(
	bg_col: Color,
	border_col: Color,
	border_w: int = 1,
	pad_x: int = 14,
	pad_y: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func style_gold_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(Color("#2a2114"), BORDER_GOLD, 2))
	btn.add_theme_stylebox_override("hover", make_button_style(Color("#3a2d19"), BORDER_GOLD_BRIGHT, 2))
	btn.add_theme_stylebox_override("pressed", make_button_style(Color("#1f180e"), BORDER_GOLD_BRIGHT, 2))
	btn.add_theme_color_override("font_color", Color("#f3dfb1"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


func style_danger_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(Color("#451013"), CRIMSON_BRIGHT, 2))
	btn.add_theme_stylebox_override("hover", make_button_style(Color("#611418"), Color("#f87171"), 2))
	btn.add_theme_stylebox_override("pressed", make_button_style(Color("#2d090b"), CRIMSON_BRIGHT, 2))
	btn.add_theme_color_override("font_color", Color("#fde8e8"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


func style_badge(lbl: Label, border_col: Color, bg_col: Color, text_col: Color) -> void:
	var sb := make_card_style(border_col, bg_col, 1, 6, 3)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	lbl.add_theme_stylebox_override("normal", sb)
	lbl.add_theme_color_override("font_color", text_col)


func state_color(state_str: String) -> Color:
	match state_str:
		"PEACEFUL":
			return EMERALD
		"UNDER_SIEGE":
			return CRIMSON_BRIGHT
		"OCCUPIED":
			return BORDER_GOLD_BRIGHT
		"REBUILDING":
			return INDIGO
		_:
			return TEXT_ASH


func corruption_color(tier_id: String) -> Color:
	match tier_id:
		"STABLE":
			return EMERALD
		"WHISPERING":
			return AMBER
		"UNSTABLE":
			return Color("#ea580c")
		"ABYSSAL_BREACH":
			return CRIMSON_BRIGHT
		_:
			return TEXT_ASH


func pathway_color(pathway_id: String) -> Color:
	var pathways: Dictionary = GameState.rules.get("pathways", {})
	if pathways.has(pathway_id):
		var hex_str := str(pathways[pathway_id].get("theme_color", ""))
		if not hex_str.is_empty():
			return Color(hex_str)
	match pathway_id:
		"veil_of_mirrors":
			return VIOLET
		"crimson_vanguard":
			return CRIMSON_BRIGHT
		"abyssal_whisper":
			return AMBER
		_:
			return BORDER_GOLD


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15

	t.set_color("font_color", "Label", TEXT_PARCHMENT)
	t.set_color("font_color", "RichTextLabel", TEXT_PARCHMENT)
	t.set_color("default_color", "RichTextLabel", TEXT_PARCHMENT)

	var panel_sb := make_card_style(BORDER_GOLD_DIM, BG_SURFACE, 1, 14, 4)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)

	var btn_normal := make_button_style(BG_ELEVATED, BORDER_GOLD_DIM, 1)
	var btn_hover := make_button_style(Color("#272331"), BORDER_GOLD, 1)
	var btn_pressed := make_button_style(Color("#121017"), BORDER_GOLD_BRIGHT, 1)
	var btn_disabled := make_button_style(Color("#121016"), Color(0.4, 0.38, 0.35, 0.25), 1)
	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("focus", "Button", btn_hover)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_color("font_color", "Button", TEXT_PARCHMENT)
	t.set_color("font_hover_color", "Button", BORDER_GOLD_BRIGHT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", TEXT_MUTED)

	var le_normal := make_button_style(BG_OBSIDIAN, BORDER_GOLD_DIM, 1, 10, 8)
	var le_focus := make_button_style(BG_OBSIDIAN, BORDER_GOLD, 1, 10, 8)
	t.set_stylebox("normal", "LineEdit", le_normal)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", TEXT_PARCHMENT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)

	var pb_bg := make_card_style(BORDER_GOLD_DIM, BG_OBSIDIAN, 1, 0, 3)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = CRIMSON
	pb_fill.set_corner_radius_all(2)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var tab_panel := make_card_style(BORDER_GOLD_DIM, BG_SURFACE, 1, 12, 4)
	t.set_stylebox("panel", "TabContainer", tab_panel)
	t.set_stylebox("tab_selected", "TabContainer", make_button_style(Color("#322216"), BORDER_GOLD_BRIGHT, 2, 14, 7))
	t.set_stylebox("tab_unselected", "TabContainer", make_button_style(BG_OBSIDIAN, BORDER_GOLD_DIM, 1, 14, 7))
	t.set_stylebox("tab_hovered", "TabContainer", make_button_style(Color("#271d22"), BORDER_GOLD, 1, 14, 7))
	t.set_color("font_selected_color", "TabContainer", BORDER_GOLD_BRIGHT)
	t.set_color("font_unselected_color", "TabContainer", TEXT_ASH)

	return t

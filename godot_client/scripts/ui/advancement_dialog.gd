extends PanelContainer

signal advanced_completed

var _title_lbl: Label
var _body_lbl: RichTextLabel
var _advance_btn: Button
var _close_btn: Button
var _busy: bool = false


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(540, 0)
	add_theme_stylebox_override("panel", OccultTheme.make_card_style(OccultTheme.BORDER_GOLD_BRIGHT, OccultTheme.BG_SURFACE, 2, 24, 6))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.text = "SEQUENCE ADVANCEMENT RITUAL"
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", OccultTheme.BORDER_GOLD_BRIGHT)
	vb.add_child(_title_lbl)

	_body_lbl = RichTextLabel.new()
	_body_lbl.bbcode_enabled = true
	_body_lbl.fit_content = true
	_body_lbl.custom_minimum_size = Vector2(0, 150)
	vb.add_child(_body_lbl)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)

	_close_btn = Button.new()
	_close_btn.text = "Cancel"
	_close_btn.pressed.connect(func() -> void:
		visible = false
	)
	hb.add_child(_close_btn)

	_advance_btn = Button.new()
	_advance_btn.text = "CONSUME POTION & ADVANCE"
	OccultTheme.style_gold_button(_advance_btn)
	_advance_btn.pressed.connect(_on_confirm_advance)
	hb.add_child(_advance_btn)


func open_modal() -> void:
	var p := GameState.current_player
	var pid := str(p.get("pathway_id", "crimson_vanguard"))
	var seq := int(p.get("sequence_level", 9))
	var chars := int(p.get("characteristics_count", 0))
	var cur_info := GameState.sequence_info(pid, seq)

	if seq <= 7:
		_body_lbl.text = (
			"[b]Current Rank:[/b] Sequence 7 — %s (%s)\n\n"
			+ "[color=#d8b467]You stand at the pinnacle of the current MVP Sequence hierarchy.[/color]"
		) % [str(cur_info.get("title", "")), GameState.pathway_name(pid)]
		_advance_btn.disabled = true
	else:
		var nxt := seq - 1
		var nxt_info := GameState.sequence_info(pid, nxt)
		var cost := int(nxt_info.get("characteristics_required", 2))
		var cur_st: Dictionary = cur_info.get("base_stats", {})
		var nxt_st: Dictionary = nxt_info.get("base_stats", {})
		_body_lbl.text = (
			"[b]Pathway:[/b] %s\n"
			+ "[b]Current:[/b] Sequence %d (%s)  ->  [color=#d8b467][b]Next:[/b] Sequence %d (%s)[/color]\n\n"
			+ "[color=#9a8f7d]%s[/color]\n\n"
			+ "[b]Vitals Ascension:[/b] HP %s -> %s  |  ATK %s -> %s  |  DEF %s -> %s\n"
			+ "[b]Ritual Cost:[/b] %d Beyonder Characteristics (You possess: [color=%s]%d[/color])"
		) % [
			GameState.pathway_name(pid),
			seq, str(cur_info.get("title", "")),
			nxt, str(nxt_info.get("title", "")),
			str(nxt_info.get("lore", "")),
			str(cur_st.get("max_hp", 0)), str(nxt_st.get("max_hp", 0)),
			str(cur_st.get("atk", 0)), str(nxt_st.get("atk", 0)),
			str(cur_st.get("def", 0)), str(nxt_st.get("def", 0)),
			cost,
			"#10b981" if chars >= cost else "#ef4444",
			chars,
		]
		_advance_btn.disabled = chars < cost
	visible = true


func _on_confirm_advance() -> void:
	if _busy:
		return
	_busy = true
	_advance_btn.disabled = true
	var res := await ApiClient.advance_sequence()
	_busy = false
	if not res["ok"]:
		GameState.notify(str(res["error_message"]), "error")
		open_modal()
		return
	var data: Dictionary = res["data"]
	GameState.current_player = data["player"]
	GameState.player_updated.emit()
	visible = false
	GameState.notify(
		"Ascended to Sequence %d: %s!" % [int(data["new_sequence"]), str(data["new_title"])],
		"success"
	)
	advanced_completed.emit()

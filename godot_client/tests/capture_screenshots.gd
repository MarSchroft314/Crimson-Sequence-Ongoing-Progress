extends SceneTree

const OUT_DIR := "C:/Users/ASUS TUF/.gemini/antigravity/brain/ff5d0d91-910b-44c5-a94c-a66d9c495df5/scratch"


func _init() -> void:
	_run.call_deferred()


func _snap(filename: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png(OUT_DIR + "/" + filename)
		print("SAVED SCREENSHOT: " + OUT_DIR + "/" + filename)


func _run() -> void:
	await process_frame
	await process_frame
	var api: Node = root.get_node("ApiClient")
	var gs: Node = root.get_node("GameState")

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main_node: Control = main_scene.instantiate()
	root.add_child(main_node)
	await create_timer(0.6).timeout

	# Switch Auth Creator preview to Algerian Pirate Corsair (Storm Sovereign) + test Anime Ability VFX
	var auth_ui: Control = main_node._screens["auth"]
	var presets: Array = gs.rules.get("character_creation", {}).get("presets", [])
	if presets.size() >= 3:
		auth_ui._apply_preset(presets[2])
	auth_ui._trigger_preview_attack()
	auth_ui._trigger_pathway_ability_preview(7)
	await create_timer(0.14).timeout
	await _snap("shot_1_auth.png")

	# Demo login -> Walkable Chibi Sanctum Hub with 6 Animated NPCs & Pathway Ultimate VFX
	var reset_res: Dictionary = await api.demo_reset()
	if bool(reset_res.get("ok", false)):
		gs.set_session(reset_res["data"])
	await create_timer(0.8).timeout
	var hub_ui: Control = main_node._screens["hub"]
	hub_ui._hero_pos = Vector2(10.0 * 56.0, 6.2 * 56.0)
	hub_ui._aim_dir = Vector2.RIGHT
	hub_ui._hub_ultimate()
	await create_timer(0.14).timeout
	await _snap("shot_2_sanctum_hub.png")

	# Open Captain Dunn's 128-Bit Animated Portrait + War Council 8-Unit Army Selector
	hub_ui._open_npc_modal("captain_dunn")
	await create_timer(0.25).timeout
	hub_ui._dialogue_modal._trigger_aura()
	await create_timer(1.5).timeout
	await _snap("shot_3_npc_shop.png")
	hub_ui._dialogue_modal.close_modal()
	await process_frame

	# Open Old Neil's 128-Bit Animated Portrait & Potion Apothecary
	hub_ui._open_npc_modal("old_neil")
	await create_timer(0.25).timeout
	hub_ui._dialogue_modal._trigger_aura()
	await create_timer(1.4).timeout
	await _snap("shot_8_old_neil_shop.png")
	hub_ui._dialogue_modal.close_modal()
	await process_frame

	# World Map with 128-Bit Framed Rival Portraits & 3-Tier Defender Badges
	main_node._switch_screen("world")
	await create_timer(0.35).timeout
	await _snap("shot_5_world_map.png")

	# Recruit Castle Gargoyle Monster (4th unit alongside starter Humans + Clockwork Hound) + Enter Live Soul Knight Delve Mid-Combat with Demigod Boss Bar
	await api.recruit_unit("ally_cathedral_gargoyle")
	await gs.refresh_player()
	var rival1_id := ""
	for d in gs.dungeons:
		if str(d.get("name", "")) == "The Fogbound Cellar":
			rival1_id = str(d.get("id", ""))

	if not rival1_id.is_empty():
		var start_res: Dictionary = await api.start_interactive_raid(rival1_id, 2026)
		if bool(start_res.get("ok", false)):
			var sess: Dictionary = start_res["data"]
			var raid_id := str(sess.get("raid_id", ""))
			var delve_ui: Control = main_node._screens["delve"]
			delve_ui.start_delve(sess)
			main_node._switch_screen("delve")
			await create_timer(0.35).timeout
			delve_ui._hero_world_pos += Vector2(108.0, 24.0)
			delve_ui._aim_dir = Vector2(1.0, 0.2).normalized()
			delve_ui._perform_hero_attack()
			delve_ui._cast_rally_skill()
			await create_timer(0.15).timeout
			await _snap("shot_4_roguelike_delve.png")

			# Complete VICTORY & inspect Dungeon Editor (Powered Humans / Monsters icons)
			await api.complete_interactive_raid(raid_id, "VICTORY", maxi(4, delve_ui._turn), delve_ui._replay_log, [])
			delve_ui._finished = true
			delve_ui._raid_id = ""
			var reb_res: Dictionary = await api.enter_rebuild(rival1_id)
			if bool(reb_res.get("ok", false)):
				var editor_ui: Control = main_node._screens["editor"]
				editor_ui.load_dungeon(reb_res["data"])
				main_node._switch_screen("editor")
				await create_timer(0.3).timeout
				await _snap("shot_6_dungeon_editor.png")

	# Grimoire Codex & 22-Pathway Ability Theatre
	var grim_ui: Control = main_node._screens["grimoire"]
	main_node._switch_screen("grimoire")
	await create_timer(0.25).timeout
	grim_ui.select_theatre_pathway("veil_of_mirrors", true)
	await create_timer(0.15).timeout
	await _snap("shot_7_grimoire_22_pathways.png")

	await api.demo_reset()
	main_node.queue_free()
	await process_frame
	quit(0)

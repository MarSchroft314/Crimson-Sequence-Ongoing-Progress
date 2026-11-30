extends SceneTree

var passed: int = 0
var failed: int = 0


func _init() -> void:
	_run.call_deferred()


func assert_true(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: %s" % label)


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		printerr("FAIL %s: expected=%s got=%s" % [label, str(expected), str(actual)])


func _run() -> void:
	await process_frame
	await process_frame

	var api: Node = root.get_node("ApiClient")
	var gs: Node = root.get_node("GameState")
	assert_true(api != null and gs != null, "Autoloads ApiClient & GameState attached to root")

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	assert_true(main_scene != null, "main.tscn loads cleanly")
	var main_node: Control = main_scene.instantiate()
	root.add_child(main_node)
	await process_frame
	assert_true(main_node.visible, "Main root scene node is visible on launch")

	# 1. Reset demo world & Demo Login
	var reset_res: Dictionary = await api.demo_reset()
	assert_true(bool(reset_res.get("ok", false)), "POST /api/auth/demo/reset succeeds")
	if bool(reset_res.get("ok", false)):
		gs.set_session(reset_res["data"])
	await process_frame
	await create_timer(0.4).timeout

	assert_true(gs.is_authenticated(), "GameState authenticated after demo login")
	assert_eq(str(gs.current_player.get("username", "")), "klein_moretti", "demo username is klein_moretti")

	# 2. Verify Full Roguelike Ruleset & World Map
	await gs.refresh_all_after_login()
	assert_eq(gs.rules.get("pathways", {}).size(), 22, "22 pathways loaded")
	assert_eq(gs.rules.get("guardians", {}).size(), 17, "17 defenders loaded (10 Monsters, 4 Powered Humans, 3 Demigods)")
	assert_eq(gs.rules.get("traps", {}).size(), 5, "5 traps loaded")
	assert_eq(gs.rules.get("artifacts", {}).size(), 8, "8 sealed artifacts loaded")
	assert_eq(gs.rules.get("consumables", {}).size(), 8, "8 potions loaded")
	assert_eq(gs.rules.get("gear", {}).size(), 8, "8 equippable gear items loaded")
	assert_eq(gs.rules.get("army_units", {}).size(), 14, "14 army unit types loaded (8 human + 6 monster)")
	var hum_rule_cnt := 0
	var mon_rule_cnt := 0
	for _uid_r in gs.rules.get("army_units", {}).keys():
		if str(gs.rules["army_units"][_uid_r].get("unit_type", "human")) == "monster":
			mon_rule_cnt += 1
		else:
			hum_rule_cnt += 1
	assert_eq(hum_rule_cnt, 8, "8 human army unit types loaded")
	assert_eq(mon_rule_cnt, 6, "6 monster army unit types loaded")
	assert_eq(gs.rules.get("npcs", {}).size(), 6, "6 Hub NPCs loaded")
	assert_eq(gs.rules.get("bounties", {}).size(), 4, "4 bounties loaded")
	assert_true(gs.dungeons.size() >= 4, "At least 4 dungeons in world map")

	var rival1_id := ""
	var seen_names: Array[String] = []
	for d in gs.dungeons:
		var dname := str(d.get("name", ""))
		seen_names.append(dname)
		if dname == "The Fogbound Cellar":
			rival1_id = str(d.get("id", ""))
	assert_true(seen_names.has("The Tingen Clocktower Vault"), "Starter dungeon present")
	assert_true(seen_names.has("Sanctum of Cinder"), "Rival 2 present")
	assert_true(seen_names.has("Cathedral of the Crimson Moon"), "Rival 3 present")
	assert_true(not rival1_id.is_empty(), "Rival 1 The Fogbound Cellar found")

	# 3. Verify Sanctum Hub, 6 Animated NPCs, Barracks Army, Training Dummy, & Typewriter Modal
	var hub_ui: Control = main_node._screens["hub"]
	assert_true(hub_ui != null, "Sanctum Hub screen present")
	assert_eq(hub_ui._npc_nodes.size(), 6, "Sanctum Hub spawned all 6 NPCs")
	assert_eq(hub_ui._army_sprites.size(), 3, "Sanctum Hub displays 3 Barracks army operatives")
	var dummy_dmg: int = hub_ui._hit_training_dummy(28)
	assert_eq(dummy_dmg, 28, "Training dummy registers Hub sparring hit")
	hub_ui._hub_skill()
	hub_ui._hub_ultimate()

	hub_ui._open_npc_modal("mr_azik")
	await process_frame
	assert_true(hub_ui._modal_backdrop.visible, "Mr. Azik interactive modal opens cleanly")
	assert_true(hub_ui._dialogue_modal._portrait_atlas != null, "128-bit animated NPC portrait AtlasTexture loaded")
	hub_ui._dialogue_modal._trigger_aura()
	assert_eq(hub_ui._dialogue_modal._portrait_frame_idx, 3, "Animated portrait aura frame activates")
	hub_ui._dialogue_modal.close_modal()
	await process_frame
	assert_true(not hub_ui._modal_backdrop.visible, "NPC modal closes cleanly")

	# 4. Dismiss/Recruit BOTH a Human & a Monster Unit (steam_bombardier + ally_cathedral_gargoyle) to 4/4, Claim army_commander, Buy Potion & Equip Gear
	var dis_res: Dictionary = await api.dismiss_unit(1)
	assert_true(bool(dis_res.get("ok", false)), "Dismiss army unit succeeds (3 -> 2)")
	var rec1_res: Dictionary = await api.recruit_unit("steam_bombardier")
	var rec2_res: Dictionary = await api.recruit_unit("ally_cathedral_gargoyle")
	assert_true(bool(rec1_res.get("ok", false)) and bool(rec2_res.get("ok", false)), "Recruit Human steam_bombardier & Monster ally_cathedral_gargoyle succeeds (2 -> 4)")
	await gs.refresh_player()
	assert_eq(gs.army_roster().size(), 4, "Army roster expanded to 4 recruited units")
	assert_true(gs.army_roster().has("steam_bombardier") and gs.army_roster().has("ally_cathedral_gargoyle"), "Recruited both Human and Monster units in roster")

	var b_army: Dictionary = await api.claim_bounty("army_commander")
	assert_true(bool(b_army.get("ok", false)), "Claim army_commander bounty succeeds")

	var gear_res: Dictionary = await api.buy_gear("nighthawk_revolver")
	assert_true(bool(gear_res.get("ok", false)), "Buy nighthawk_revolver succeeds")
	var eq_res: Dictionary = await api.equip_gear("weapon", "nighthawk_revolver")
	assert_true(bool(eq_res.get("ok", false)), "Equip nighthawk_revolver succeeds")
	await gs.refresh_player()
	var eq: Dictionary = gs.current_player.get("equipped_gear_json", {})
	assert_eq(str(eq.get("weapon", "")), "nighthawk_revolver", "Nighthawk Revolver equipped in weapon slot")

	# 5. Soul Knight Real-Time Delve: start -> abort -> restart -> Attack / Skill / Dash -> VICTORY -> OCCUPIED
	var start1: Dictionary = await api.start_interactive_raid(rival1_id, 2026)
	assert_true(bool(start1.get("ok", false)), "POST /api/raids/interactive/start succeeds")
	var sess1: Dictionary = start1.get("data", {})
	var raid1_id := str(sess1.get("raid_id", ""))
	assert_true(not raid1_id.is_empty(), "Interactive raid_id returned")
	assert_eq(sess1.get("army_units", []).size(), 4, "Interactive delve session includes 4 army units")
	var sess_has_human := false
	var sess_has_monster := false
	for su in sess1.get("army_units", []):
		if str(su.get("unit_type", "human")) == "monster":
			sess_has_monster = true
		else:
			sess_has_human = true
	assert_true(sess_has_human and sess_has_monster, "Interactive delve session includes both human and monster unit_types")

	var abort_res: Dictionary = await api.abort_interactive_raid(raid1_id)
	assert_true(bool(abort_res.get("ok", false)), "POST /api/raids/{id}/abort succeeds")
	await gs.load_dungeons()
	var rival1_state := ""
	for d in gs.dungeons:
		if str(d.get("id", "")) == rival1_id:
			rival1_state = str(d.get("state", ""))
	assert_eq(rival1_state, "PEACEFUL", "Aborted interactive delve releases lock back to PEACEFUL")

	var start2: Dictionary = await api.start_interactive_raid(rival1_id, 2027)
	assert_true(bool(start2.get("ok", false)), "Second interactive delve start succeeds")
	var sess2: Dictionary = start2.get("data", {})
	var raid2_id := str(sess2.get("raid_id", ""))

	var delve_ui: Control = main_node._screens["delve"]
	delve_ui.start_delve(sess2)
	main_node._switch_screen("delve")
	await process_frame
	assert_true(delve_ui._enemies.size() >= 1, "Soul Knight Delve spawned monsters")
	assert_eq(delve_ui._allies.size(), 4, "Soul Knight Delve spawned 4 army units")
	var ally_has_human := false
	var ally_has_monster := false
	for av in delve_ui._allies:
		if str(av.get("unit_type", "human")) == "monster":
			ally_has_monster = true
		else:
			ally_has_human = true
	assert_true(ally_has_human and ally_has_monster, "Soul Knight Delve spawned mixed Human and Monster allies")
	assert_true(not delve_ui._find_demigod_enemy().is_empty(), "Delve spawned Tier 3 Demigod Owner Boss")
	var has_human_tier := false
	for e_v in delve_ui._enemies:
		if str(e_v.get("category", "")) == "powered_human":
			has_human_tier = true
	assert_true(has_human_tier, "Delve spawned Tier 2 Powered Human Rogue Beyonder")

	# Exercise real-time Soul Knight movement, attack, skill, ultimate & dash
	delve_ui._attempt_hero_step(Vector2i(1, 0))
	delve_ui._perform_hero_attack()
	delve_ui._cast_pathway_skill()
	delve_ui._cast_rally_skill()
	delve_ui._trigger_dash()
	await process_frame
	assert_true(delve_ui._replay_log.size() >= 2, "Real-time Soul Knight actions recorded replay events")

	var comp_res: Dictionary = await api.complete_interactive_raid(
		raid2_id,
		"VICTORY",
		maxi(4, delve_ui._turn),
		delve_ui._replay_log,
		["crimson_vitality_potion"]
	)
	assert_true(bool(comp_res.get("ok", false)), "POST /api/raids/{id}/complete VICTORY succeeds")
	var comp_data: Dictionary = comp_res.get("data", {})
	assert_eq(str(comp_data.get("updated_dungeon_state", "")), "OCCUPIED", "Rival 1 transitions to OCCUPIED")
	assert_eq(
		str(comp_data.get("updated_dungeon_owner_id", "")),
		str(gs.current_player.get("id", "")),
		"Ownership transferred to Demo DM"
	)
	delve_ui._finished = true
	delve_ui._raid_id = ""

	# Drive Replay Viewer UI with completed delve payload
	var replay_ui: Control = main_node._screens["replay"]
	replay_ui.load_raid(comp_data)
	main_node._switch_screen("replay")
	await process_frame
	assert_true(replay_ui._events.size() >= 1, "Replay Viewer loaded interactive delve events")

	# 6. Enter Rebuild Mode -> test BFS rejection & valid tile edit save
	var reb_res: Dictionary = await api.enter_rebuild(rival1_id)
	assert_true(bool(reb_res.get("ok", false)), "POST /rebuild succeeds on conquered dungeon")
	var detail: Dictionary = reb_res.get("data", {})
	assert_eq(str(detail.get("state", "")), "REBUILDING", "Dungeon state is REBUILDING")

	var editor_ui: Control = main_node._screens["editor"]
	editor_ui.load_dungeon(detail)
	main_node._switch_screen("editor")
	await process_frame

	for y in 10:
		editor_ui._paint_tile(Vector2i(4, y), "WALL", null)
	var bad_save: Dictionary = await api.save_layout(rival1_id, editor_ui.collect_tiles_array(), false)
	assert_true(not bool(bad_save.get("ok", false)), "Blocked layout rejected by server BFS")
	assert_eq(int(bad_save.get("status", 0)), 422, "Blocked layout status is 422")
	assert_eq(str(bad_save.get("error_code", "")), "UNREACHABLE_CORE", "Blocked layout code is UNREACHABLE_CORE")

	editor_ui.load_dungeon(detail)
	editor_ui._paint_tile(Vector2i(4, 2), "TRAP", "alchemical_miasma")
	var good_save: Dictionary = await api.save_layout(rival1_id, editor_ui.collect_tiles_array(), true)
	assert_true(bool(good_save.get("ok", false)), "Valid layout save + finalize succeeds")
	var saved_d: Dictionary = good_save.get("data", {})
	assert_eq(str(saved_d.get("state", "")), "PEACEFUL", "Finalized dungeon returns to PEACEFUL")
	assert_eq(int(saved_d.get("trap_count", 0)), 3, "Trap edit persisted (trap_count=3)")

	# 7. Sequence Advancement 9 -> 8 & Bounty Claims
	await gs.refresh_player()
	var adv_res: Dictionary = await api.advance_sequence()
	assert_true(bool(adv_res.get("ok", false)), "POST /api/players/advance succeeds")
	if bool(adv_res.get("ok", false)):
		assert_eq(int(adv_res["data"].get("new_sequence", 0)), 8, "Sequence advanced to 8")

	var b1: Dictionary = await api.claim_bounty("first_blood")
	var b3: Dictionary = await api.claim_bounty("sequence_eight")
	assert_true(bool(b1.get("ok", false)) and bool(b3.get("ok", false)), "Claimed first_blood and sequence_eight bounties cleanly")

	await gs.refresh_player()
	var before_pot := int(gs.current_player.get("consumable_inventory", {}).get("crimson_vitality_potion", 0))
	var potion_res: Dictionary = await api.buy_potion("crimson_vitality_potion", 1)
	assert_true(bool(potion_res.get("ok", false)), "Buy crimson_vitality_potion succeeds")
	await gs.refresh_player()
	var after_pot := int(gs.current_player.get("consumable_inventory", {}).get("crimson_vitality_potion", 0))
	assert_eq(after_pot, before_pot + 1, "Potion quantity incremented by 1")

	# 7b. Verify all 22 Pathway Ability VFX spawn cleanly in Grimoire Theatre
	var grim_ui: Control = main_node._screens["grimoire"]
	main_node._switch_screen("grimoire")
	await process_frame
	var pathways_map: Dictionary = gs.rules.get("pathways", {})
	var spawned_vfx := 0
	for pid_v in pathways_map.keys():
		var pid := str(pid_v)
		grim_ui.select_theatre_pathway(pid, false)
		var vnode: PathwayAbilityVfx = grim_ui.trigger_theatre_vfx("ultimate")
		if vnode != null:
			spawned_vfx += 1
	assert_eq(spawned_vfx, 22, "All 22 Pathway Ability VFX spawned cleanly in Grimoire Theatre")

	# 7c. Verify all 6 NPC 128-bit studio strips & core painted UI chrome load cleanly via SpriteBank
	var sb: Node = root.get_node("SpriteBank")
	for npc_id: String in ["old_neil", "captain_dunn", "madame_daly", "archivist_roselle", "mr_azik", "miss_sharron"]:
		var ntex: Texture2D = sb.portrait_anim(npc_id)
		assert_true(ntex != null and ntex.get_width() >= 256, "NPC animated studio strip loaded (>=256px): %s" % npc_id)
	for ui_key: String in ["boss_bar_frame", "astrolabe_ring", "ritual_pedestal", "hotkey_bar_frame", "potion_rack_frame", "portrait_filigree_frame", "nameplate_banner", "hero_medallion_frame", "bg_sanctum_cathedral", "bg_grimoire_curtain", "bg_world_map_parchment"]:
		var utex: Texture2D = sb.ui(ui_key)
		assert_true(utex != null, "Painted UI chrome loaded non-null: %s" % ui_key)
	for c_tile: String in ["castle_floor_0", "castle_wall_north", "castle_wall_window", "castle_wall_battlement", "castle_gate", "castle_dais_step", "castle_throne", "castle_throne_dark"]:
		var ctex: Texture2D = sb.tile(c_tile)
		assert_true(ctex != null, "Castle tile loaded non-null: %s" % c_tile)
	assert_true(sb.tile_sheet("castle_brazier") != null, "Castle brazier animated sheet loaded non-null")
	for m_uid: String in ["ally_clockwork_hound", "ally_cathedral_gargoyle", "ally_mirror_marionette", "ally_plague_apothecary", "ally_whispering_stalker", "ally_crimson_abomination"]:
		var atex: Texture2D = sb.army_sheet(m_uid)
		assert_true(atex != null, "Allied monster sprite loaded non-null: %s" % m_uid)

	# 7d. Verify offline rules_cache.json contains all 22 Pathways
	assert_true(FileAccess.file_exists("res://assets/data/rules_cache.json"), "Offline rules_cache.json exists")
	var cache_raw := FileAccess.get_file_as_string("res://assets/data/rules_cache.json")
	var cache_parsed: Variant = JSON.parse_string(cache_raw)
	assert_true(cache_parsed is Dictionary and cache_parsed.get("pathways", {}).size() == 22, "Offline rules_cache.json contains 22 pathways")

	# 8. Custom Character Creation Registration with 22-Pathway Option (storm_sovereign)
	var uniq := "godot_dm_%d" % int(Time.get_unix_time_from_system())
	var reg_res: Dictionary = await api.register_character({
		"username": uniq,
		"password": "occult_password",
		"dungeon_name": "Storm Sovereign Lighthouse",
		"pathway_id": "storm_sovereign",
		"origin_id": "tarot_heretic",
		"trait_id": "phantom_reflex",
		"crest_id": "crimson_moon",
		"starter_artifact_id": "silver_pendulum",
		"appearance": {
			"hat": "tricorne",
			"coat": "midnight",
			"weapon": "silver_cane_sword",
		},
	})
	assert_true(bool(reg_res.get("ok", false)), "Custom character creation register succeeds")
	assert_eq(int(reg_res.get("status", 0)), 201, "Register returns 201 Created")

	# Restore clean demo state before exiting
	await api.demo_reset()
	main_node.queue_free()
	await process_frame
	await process_frame

	print("GODOT_E2E_SUMMARY: passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)

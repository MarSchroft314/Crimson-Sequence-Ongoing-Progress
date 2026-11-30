class_name PathwayAbilityVfx
extends Node2D

var _anim: String = "cinder_cleave"
var _primary: Color = Color("#ef4444")
var _secondary: Color = Color("#ffffff")
var _accent: Color = Color("#f97316")
var _radius: float = 155.0
var _duration: float = 0.62
var _elapsed: float = 0.0
var _dir: Vector2 = Vector2.RIGHT
var _tier_scale: float = 1.0


static func spawn_ability(
	parent: Node,
	vfx_spec: Dictionary,
	origin: Vector2,
	dir: Vector2 = Vector2.RIGHT,
	tier_scale: float = 1.0,
	z: int = 28
) -> PathwayAbilityVfx:
	if parent == null:
		return null
	var anim_id := str(vfx_spec.get("animation", "cinder_cleave"))
	var sheet_id := str(vfx_spec.get("sheet", ""))
	var p_col := Color(str(vfx_spec.get("primary_color", "#d8b467")))
	var s_col := Color(str(vfx_spec.get("secondary_color", "#ffffff")))
	var a_col := Color(str(vfx_spec.get("accent_color", "#ef4444")))
	var rad := float(vfx_spec.get("radius", 155.0)) * clampf(tier_scale, 0.55, 2.2)
	var dur := maxf(0.32, float(vfx_spec.get("duration", 0.58)))
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT

	var node := PathwayAbilityVfx.new()
	node._anim = anim_id
	node._primary = p_col
	node._secondary = s_col
	node._accent = a_col
	node._radius = rad
	node._duration = dur
	node._dir = d
	node._tier_scale = tier_scale
	node.position = origin
	node.z_index = z
	parent.add_child(node)

	if not sheet_id.is_empty():
		var sh_scale := (rad / 100.0) * 1.15
		PixelVfx.spawn(parent, sheet_id, 5, origin, d.angle() if sheet_id != "anime_mirror_abyss" else 0.0, sh_scale, 13.0, z + 1, true, Color(1.0, 1.0, 1.0, 0.92))

	return node


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_elapsed / maxf(0.05, _duration), 0.0, 1.0)
	var fade := 1.0 - pow(maxf(0.0, (t - 0.55) / 0.45), 1.6)
	var impact := clampf((t - 0.08) / 0.45, 0.0, 1.0)
	var r := _radius * (0.35 + 0.72 * sin(minf(1.0, t * 1.4) * PI * 0.5))
	var rot := _dir.angle()

	var p := Color(_primary.r, _primary.g, _primary.b, fade)
	var s := Color(_secondary.r, _secondary.g, _secondary.b, fade)
	var a := Color(_accent.r, _accent.g, _accent.b, fade)
	var w_hot := Color(1.0, 1.0, 1.0, fade * 0.95)
	var ink := Color(0.04, 0.03, 0.06, fade * 0.85)

	# Universal anime anticipation flash & outer speed-ring
	if t < 0.25:
		var f_r := r * (0.28 + t * 1.4)
		draw_circle(Vector2.ZERO, f_r * 0.45, Color(s.r, s.g, s.b, (1.0 - t * 4.0) * 0.55))
	draw_arc(Vector2.ZERO, r * 0.96, 0.0, TAU, 48, Color(p.r, p.g, p.b, fade * 0.48), 2.5)
	for i in 12:
		var ang := rot + float(i) * (TAU / 12.0) + t * 0.5
		var sp0 := Vector2.from_angle(ang) * (r * (0.45 + 0.35 * impact))
		var sp1 := Vector2.from_angle(ang) * (r * (0.85 + 0.40 * impact))
		draw_line(sp0, sp1, Color(s.r, s.g, s.b, fade * 0.45), 1.8)

	match _anim:
		"mirror_shatter":
			# Hexagon cracking mirror + flying reflective glass shards + spirit threads
			var hex_r := r * (0.72 - 0.15 * impact)
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(Vector2.from_angle(rot + float(i) * TAU / 6.0) * hex_r)
			draw_colored_polygon(pts, Color(p.r, p.g, p.b, fade * 0.18))
			for i in 6:
				draw_line(pts[i], pts[(i + 1) % 6], s, 3.0)
				draw_line(Vector2.ZERO, pts[i] * (0.6 + 0.55 * impact), a, 2.2)
			for k in 10:
				var sa := rot + float(k) * (TAU / 10.0) + t * 2.2
				var sd := r * (0.25 + 0.82 * impact)
				var sc := Vector2.from_angle(sa) * sd
				var sh := PackedVector2Array([sc + Vector2.from_angle(sa) * 14.0, sc + Vector2.from_angle(sa + 2.1) * 8.0, sc + Vector2.from_angle(sa - 2.1) * 8.0])
				draw_colored_polygon(sh, s if k % 2 == 0 else p)

		"astral_rift":
			# Spatial diamond portal + 3 converging constellation beams
			var slit := r * (0.88 * sin(minf(1.0, t * 1.6) * PI * 0.5))
			var dia := PackedVector2Array([
				Vector2.from_angle(rot) * slit * 0.28,
				Vector2.from_angle(rot + PI * 0.5) * slit,
				Vector2.from_angle(rot + PI) * slit * 0.28,
				Vector2.from_angle(rot - PI * 0.5) * slit,
			])
			draw_colored_polygon(dia, Color(p.r, p.g, p.b, fade * 0.35))
			draw_polyline(dia + PackedVector2Array([dia[0]]), w_hot, 3.0)
			for b: float in [-0.36, 0.0, 0.36]:
				var dir_b := Vector2.from_angle(rot + b)
				draw_line(-dir_b * r * 0.3, dir_b * r * 1.15, p, 8.0)
				draw_line(-dir_b * r * 0.3, dir_b * r * 1.15, w_hot, 3.2)

		"clockwork_steal":
			# Rotating antique monocle + interlocking Roman clock gears + time stop crosshairs
			draw_arc(Vector2.ZERO, r * 0.68, 0.0, TAU, 40, p, 5.0)
			draw_arc(Vector2.ZERO, r * 0.52, -t * 4.0, -t * 4.0 + TAU * 0.85, 32, a, 3.0)
			for tick_i in 12:
				var ta := float(tick_i) * TAU / 12.0 + t * 0.8
				draw_line(Vector2.from_angle(ta) * r * 0.58, Vector2.from_angle(ta) * r * 0.72, s, 2.5)
			# Clock hands snapping shut
			draw_line(Vector2.ZERO, Vector2.from_angle(-PI * 0.5 + t * 8.0) * r * 0.62, w_hot, 3.8)
			draw_line(Vector2.ZERO, Vector2.from_angle(t * 2.0) * r * 0.40, s, 4.2)

		"eldritch_eye_beam":
			# Splitting vertical golden-crimson Mind Eye + psychic madness waves
			var ew := r * 0.88
			var eh := r * 0.48 * sin(minf(1.0, t * 2.1) * PI * 0.5)
			var pts_top := PackedVector2Array([Vector2(-ew, 0), Vector2(0, -eh), Vector2(ew, 0), Vector2(0, eh)])
			draw_colored_polygon(pts_top, Color(a.r, a.g, a.b, fade * 0.42))
			draw_polyline(pts_top + PackedVector2Array([pts_top[0]]), p, 3.2)
			# Vertical dragon pupil
			var slit_w := 6.0 + 10.0 * (1.0 - impact)
			var pup := PackedVector2Array([Vector2(-slit_w, 0), Vector2(0, -eh * 0.85), Vector2(slit_w, 0), Vector2(0, eh * 0.85)])
			draw_colored_polygon(pup, w_hot)
			for ring_i in 3:
				draw_arc(Vector2.ZERO, r * (0.35 + ring_i * 0.25 + impact * 0.2), 0.0, TAU, 36, Color(p.r, p.g, p.b, fade * 0.55), 2.2)

		"lightning_tempest":
			# Jagged forked azure thunderbolts + vortex water arcs
			draw_arc(Vector2.ZERO, r * 0.78, t * 8.0, t * 8.0 + PI * 1.4, 32, p, 7.0)
			draw_arc(Vector2.ZERO, r * 0.55, -t * 10.0, -t * 10.0 + PI * 1.3, 28, w_hot, 4.0)
			for b_idx in 6:
				var ba := rot + float(b_idx) * (TAU / 6.0)
				var pt0 := Vector2.ZERO
				for seg in 4:
					var frac := float(seg + 1) / 4.0
					var jit := sin((t * 45.0) + seg * 3.1 + b_idx * 1.7) * 16.0
					var pt1 := Vector2.from_angle(ba) * (r * 0.95 * frac) + Vector2.from_angle(ba + PI * 0.5) * jit
					draw_line(pt0, pt1, p, 5.5)
					draw_line(pt0, pt1, w_hot, 2.2)
					pt0 = pt1

		"solar_pillar":
			# Descending radiant gold sunbeam pillar + 12-ray sunburst halo
			var col_w := r * 0.36 * (1.15 - 0.35 * impact)
			draw_rect(Rect2(-col_w, -r * 1.35, col_w * 2.0, r * 1.55), Color(p.r, p.g, p.b, fade * 0.42))
			draw_rect(Rect2(-col_w * 0.45, -r * 1.35, col_w * 0.9, r * 1.55), w_hot)
			draw_circle(Vector2.ZERO, r * 0.44, Color(p.r, p.g, p.b, fade * 0.5))
			for ray_i in 12:
				var ra := float(ray_i) * TAU / 12.0 + t * 2.2
				draw_line(Vector2.from_angle(ra) * (r * 0.25), Vector2.from_angle(ra) * (r * 0.98), s, 3.5)

		"omniscient_runes":
			# Geometric White Tower triangle/circle reticle + converging sapphire beams
			for s_i in 2:
				var spin := t * (3.0 if s_i == 0 else -4.0)
				var tri := PackedVector2Array()
				for k in 3:
					tri.append(Vector2.from_angle(spin + float(k) * TAU / 3.0) * (r * (0.82 - s_i * 0.22)))
				draw_polyline(tri + PackedVector2Array([tri[0]]), p if s_i == 0 else s, 3.0)
			draw_arc(Vector2.ZERO, r * 0.78, 0.0, TAU, 36, s, 2.4)
			for beam_k in 4:
				var ang := float(beam_k) * PI * 0.5 + t * 1.8
				draw_line(Vector2.from_angle(ang) * r * 0.95, Vector2.ZERO, p, 4.5)
			draw_circle(Vector2.ZERO, r * 0.20, w_hot)

		"shadow_tendrils":
			# Inverted crimson cross + 8 writhing dark abyssal tentacles
			draw_line(Vector2(0, -r * 0.72), Vector2(0, r * 0.85), p, 7.0)
			draw_line(Vector2(-r * 0.55, r * 0.28), Vector2(r * 0.55, r * 0.28), p, 6.0)
			draw_line(Vector2(0, -r * 0.72), Vector2(0, r * 0.85), w_hot, 2.2)
			for t_idx in 8:
				var ba := float(t_idx) * TAU / 8.0 + 0.25
				var prev := Vector2.ZERO
				for step_i in 5:
					var f := float(step_i + 1) / 5.0
					var wave := sin(t * 16.0 + step_i * 1.4 + t_idx) * 14.0
					var cur := Vector2.from_angle(ba) * (r * 0.95 * f) + Vector2.from_angle(ba + PI * 0.5) * wave
					draw_line(prev, cur, ink, 7.0 * (1.1 - f * 0.6))
					draw_line(prev, cur, p, 3.2 * (1.1 - f * 0.6))
					prev = cur

		"evernight_moon":
			# Sweeping Crimson-Rimmed Midnight Crescent + starlight sparkles
			draw_arc(Vector2.ZERO, r * 0.80, rot - 1.35, rot + 1.35, 36, ink, 18.0)
			draw_arc(Vector2.ZERO, r * 0.78, rot - 1.35, rot + 1.35, 36, p, 12.0)
			draw_arc(Vector2.ZERO, r * 0.82, rot - 1.25, rot + 1.25, 36, a, 4.5)
			draw_arc(Vector2.ZERO, r * 0.74, rot - 1.1, rot + 1.1, 32, w_hot, 3.0)
			for st in 8:
				var sa := float(st) * TAU / 8.0 - t * 2.5
				var sp := Vector2.from_angle(sa) * (r * (0.42 + 0.45 * sin(sa * 2.0 + t)))
				draw_line(sp + Vector2(-7, 0), sp + Vector2(7, 0), w_hot, 2.0)
				draw_line(sp + Vector2(0, -7), sp + Vector2(0, 7), w_hot, 2.0)

		"soul_scythe":
			# Twin turquoise underworld scythe crescent arcs + jade soul wisps
			draw_arc(Vector2.ZERO, r * 0.85, rot - 1.65 + impact * 0.6, rot + 1.35 + impact * 0.6, 36, p, 12.0)
			draw_arc(Vector2.ZERO, r * 0.76, rot - 1.45 + impact * 0.6, rot + 1.25 + impact * 0.6, 32, w_hot, 4.5)
			draw_arc(Vector2.ZERO, r * 0.58, rot + PI - 1.3, rot + PI + 1.3, 28, a, 7.0)
			for w_i in 6:
				var wa := float(w_i) * TAU / 6.0 + t * 5.0
				var wp := Vector2.from_angle(wa) * (r * 0.65)
				draw_circle(wp, 7.5, p)
				draw_circle(wp, 3.5, w_hot)

		"dawn_cleave", "cinder_cleave":
			# Twin/blazing anime sword crescent wave + black ink speed-streaks!
			draw_arc(Vector2.ZERO, r * 0.88, rot - 1.55, rot + 1.55, 40, ink, 20.0)
			draw_arc(Vector2.ZERO, r * 0.84, rot - 1.50, rot + 1.50, 40, a, 14.0)
			draw_arc(Vector2.ZERO, r * 0.79, rot - 1.38, rot + 1.38, 36, p, 9.0)
			draw_arc(Vector2.ZERO, r * 0.75, rot - 1.25, rot + 1.25, 32, w_hot, 4.2)
			for sp_i in 9:
				var ang := rot - 1.2 + float(sp_i) * 0.30
				var d0 := Vector2.from_angle(ang) * (r * 0.45)
				var d1 := Vector2.from_angle(ang) * (r * (0.95 + 0.3 * impact))
				draw_line(d0, d1, ink, 3.5)
				draw_line(d0, d1, s, 1.8)

		"black_frost_web":
			# Expanding crystalline frost spider-web + magenta black-flame shards
			var spokes := 8
			for sp in spokes:
				var ang := float(sp) * TAU / float(spokes) + rot * 0.2
				draw_line(Vector2.ZERO, Vector2.from_angle(ang) * r * 0.92, s, 2.5)
			for ring: float in [0.35, 0.62, 0.88]:
				var wpts := PackedVector2Array()
				for sp in spokes + 1:
					var ang := float(sp % spokes) * TAU / float(spokes) + rot * 0.2
					wpts.append(Vector2.from_angle(ang) * (r * ring))
				draw_polyline(wpts, p if ring > 0.5 else w_hot, 2.6)
			draw_circle(Vector2.ZERO, r * 0.25, Color(ink.r, ink.g, ink.b, fade * 0.75))

		"arcane_constellation":
			# Luminous violet pentagram star map + falling meteors
			var ppts := PackedVector2Array()
			for i in 5:
				ppts.append(Vector2.from_angle(t * 2.2 + float(i) * TAU / 5.0 - PI * 0.5) * r * 0.82)
			for i in 5:
				draw_line(ppts[i], ppts[(i + 2) % 5], p, 3.5)
				draw_line(ppts[i], ppts[(i + 2) % 5], w_hot, 1.5)
				draw_circle(ppts[i], 6.5, s)
			draw_arc(Vector2.ZERO, r * 0.88, 0.0, TAU, 44, s, 2.5)

		"brass_sawblade":
			# 3 orbiting serrated brass steampunk gears + white-hot steam bursts
			for g_i in 3:
				var ga := t * 7.5 + float(g_i) * (TAU / 3.0)
				var gc := Vector2.from_angle(ga) * (r * 0.45)
				var gr := r * 0.34
				draw_circle(gc, gr * 0.72, Color(p.r, p.g, p.b, fade * 0.35))
				draw_arc(gc, gr * 0.72, 0.0, TAU, 24, p, 4.5)
				for tooth in 8:
					var ta := t * 14.0 + float(tooth) * (TAU / 8.0)
					draw_line(gc + Vector2.from_angle(ta) * (gr * 0.68), gc + Vector2.from_angle(ta) * (gr * 1.05), w_hot, 3.2)

		"fate_dice_meteor":
			# Tumbling silver polyhedral Fate Die + emerald luck ribbons + silver coins
			var d_sz := r * 0.42 * (1.2 - 0.3 * impact)
			var spin := t * 9.0
			var sq := PackedVector2Array()
			for k in 6:
				sq.append(Vector2.from_angle(spin + float(k) * TAU / 6.0) * d_sz)
			draw_colored_polygon(sq, Color(p.r, p.g, p.b, fade * 0.45))
			draw_polyline(sq + PackedVector2Array([sq[0]]), w_hot, 3.0)
			draw_arc(Vector2.ZERO, r * 0.78, spin, spin + PI * 1.5, 32, a, 5.5)
			draw_arc(Vector2.ZERO, r * 0.62, -spin, -spin + PI * 1.2, 28, w_hot, 3.0)

		"thorn_blossom":
			# Barbed emerald vines + blooming crimson lotus petals
			for v_i in 6:
				var va := float(v_i) * TAU / 6.0 + t * 1.4
				var vp := Vector2.from_angle(va) * (r * 0.72 * (0.3 + 0.7 * impact))
				draw_line(Vector2.ZERO, vp, p, 5.0)
				draw_circle(vp, 12.0, Color(a.r, a.g, a.b, fade * 0.78))
				draw_circle(vp, 5.0, w_hot)
			draw_circle(Vector2.ZERO, r * 0.28, a)
			draw_circle(Vector2.ZERO, r * 0.14, w_hot)

		"crimson_bat_eclipse":
			# Giant scarlet blood moon + sweeping jagged bat-wing shadow arc
			draw_circle(Vector2(0, -r * 0.15), r * 0.42, Color(p.r, p.g, p.b, fade * 0.55))
			draw_arc(Vector2(0, -r * 0.15), r * 0.44, 0.0, TAU, 36, w_hot, 2.5)
			for b_i in 7:
				var ba := rot - 1.1 + float(b_i) * 0.36 + t * 2.5
				var bp := Vector2.from_angle(ba) * (r * (0.45 + 0.45 * impact))
				var wing := PackedVector2Array([bp + Vector2(-12, -5), bp + Vector2(0, 5), bp + Vector2(12, -5), bp])
				draw_colored_polygon(wing, ink if b_i % 2 == 0 else p)

		"hellfire_claws":
			# Triple parallel demonic claw slashes + magenta-crimson sulfur fire
			var perp := Vector2(-_dir.y, _dir.x)
			for off: float in [-24.0, 0.0, 24.0]:
				var p0 := -_dir * r * 0.65 + perp * off
				var p1 := _dir * (r * (0.85 * minf(1.0, t * 2.2))) + perp * off
				draw_line(p0, p1, ink, 11.0)
				draw_line(p0, p1, p, 7.0)
				draw_line(p0, p1, a, 3.8)
				draw_line(p0, p1, w_hot, 1.8)

		"spectral_chains":
			# Crisp crisscrossing heavy ethereal iron chains + crimson core lock
			for ch in 4:
				var ca := float(ch) * PI * 0.25 + 0.2
				var dir_c := Vector2.from_angle(ca)
				var len_c := r * 0.95 * minf(1.0, t * 2.5)
				for k in range(-4, 5):
					var link_c := dir_c * (float(k) * (len_c * 0.22))
					draw_arc(link_c, 7.0, 0.0, TAU, 12, p if k % 2 == 0 else w_hot, 2.6)
			draw_circle(Vector2.ZERO, r * 0.22, a)

		"iron_verdict_pillar":
			# Gilded Scales of Law overhead + descending golden verdict beam
			var bar_y := -r * 0.58
			draw_line(Vector2(-r * 0.62, bar_y), Vector2(r * 0.62, bar_y), p, 5.0)
			draw_line(Vector2(0, bar_y - 18.0), Vector2(0, r * 0.85), p, 14.0 * (1.2 - 0.4 * impact))
			draw_line(Vector2(0, bar_y - 18.0), Vector2(0, r * 0.85), w_hot, 5.0)
			draw_circle(Vector2(-r * 0.56, bar_y + 22.0), 14.0, s)
			draw_circle(Vector2(r * 0.56, bar_y + 22.0), 14.0, s)

		"gravity_distortion", _:
			# Warping obsidian-gold concentric gravity rings + geometric fracture lines
			for g_ring: float in [0.35, 0.62, 0.90]:
				draw_arc(Vector2.ZERO, r * g_ring * (1.1 - 0.25 * impact), 0.0, TAU, 40, p if g_ring > 0.5 else a, 4.5)
			for k in 8:
				var ga := float(k) * TAU / 8.0 + t * 3.0
				draw_line(Vector2.from_angle(ga) * (r * 0.22), Vector2.from_angle(ga + 0.35) * (r * 0.92), w_hot, 2.4)

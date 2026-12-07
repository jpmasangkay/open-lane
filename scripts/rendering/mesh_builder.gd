class_name MeshBuilder
extends RefCounted
## Pure SurfaceTool procedural mesh emitter for flat-shaded low-poly geometry.
## Emits explicit flat face normals while packing smooth corner normals into (UV.x, UV.y, UV2.x)
## so outline_hull.gdshader extrudes watertight 2px silhouettes without corner cracks.

const MAX_TRIANGLES: int = 100000

var _st: SurfaceTool = SurfaceTool.new()
var _triangle_count: int = 0
var _begun: bool = false


func begin() -> void:
	_st.clear()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle_count = 0
	_begun = true


func get_triangle_count() -> int:
	return _triangle_count


func is_empty() -> bool:
	return _triangle_count == 0


func commit() -> ArrayMesh:
	assert(_begun, "MeshBuilder.commit() called before begin()")
	_begun = false
	if _triangle_count == 0:
		return ArrayMesh.new()
	return _st.commit()


func add_triangle(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	sn0: Vector3 = Vector3.ZERO,
	sn1: Vector3 = Vector3.ZERO,
	sn2: Vector3 = Vector3.ZERO
) -> void:
	assert(_begun, "MeshBuilder.begin() must be called before adding geometry")
	assert(_triangle_count < MAX_TRIANGLES, "MeshBuilder exceeded MAX_TRIANGLES (%d)" % MAX_TRIANGLES)

	var edge1: Vector3 = p1 - p0
	var edge2: Vector3 = p2 - p0
	var cross_n: Vector3 = edge2.cross(edge1)
	if cross_n.length_squared() <= 1e-10:
		return
	var face_n: Vector3 = cross_n.normalized()

	var n0: Vector3 = sn0.normalized() if sn0.length_squared() > 1e-6 else face_n
	var n1: Vector3 = sn1.normalized() if sn1.length_squared() > 1e-6 else face_n
	var n2: Vector3 = sn2.normalized() if sn2.length_squared() > 1e-6 else face_n

	_emit_vertex(p0, face_n, c0, n0)
	_emit_vertex(p1, face_n, c1, n1)
	_emit_vertex(p2, face_n, c2, n2)
	_triangle_count += 1


func add_quad(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color,
	sn0: Vector3 = Vector3.ZERO,
	sn1: Vector3 = Vector3.ZERO,
	sn2: Vector3 = Vector3.ZERO,
	sn3: Vector3 = Vector3.ZERO
) -> void:
	add_triangle(p0, p1, p2, c0, c1, c2, sn0, sn1, sn2)
	add_triangle(p0, p2, p3, c0, c2, c3, sn0, sn2, sn3)


func add_box(
	center: Vector3,
	size: Vector3,
	color: Color,
	rot_euler: Vector3 = Vector3.ZERO,
	bottom_ao: float = 1.0
) -> void:
	var basis: Basis = Basis.from_euler(rot_euler)
	var xform: Transform3D = Transform3D(basis, center)
	add_box_transformed(xform, size, color, bottom_ao)


func add_box_transformed(
	xform: Transform3D,
	size: Vector3,
	color: Color,
	bottom_ao: float = 1.0
) -> void:
	var h: Vector3 = size * 0.5
	if h.x <= 0.0 or h.y <= 0.0 or h.z <= 0.0:
		return

	var local_corners: PackedVector3Array = [
		Vector3(-h.x, -h.y, -h.z), # 0: back-bottom-left
		Vector3(h.x, -h.y, -h.z),  # 1: back-bottom-right
		Vector3(h.x, h.y, -h.z),   # 2: back-top-right
		Vector3(-h.x, h.y, -h.z),  # 3: back-top-left
		Vector3(-h.x, -h.y, h.z),  # 4: front-bottom-left
		Vector3(h.x, -h.y, h.z),   # 5: front-bottom-right
		Vector3(h.x, h.y, h.z),    # 6: front-top-right
		Vector3(-h.x, h.y, h.z),   # 7: front-top-left
	]

	var world_corners: PackedVector3Array = PackedVector3Array()
	world_corners.resize(8)
	var smooth_normals: PackedVector3Array = PackedVector3Array()
	smooth_normals.resize(8)
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(8)

	var basis_n: Basis = xform.basis.orthonormalized()
	var top_c: Color = color
	var bot_c: Color = Color(color.r * bottom_ao, color.g * bottom_ao, color.b * bottom_ao, color.a)

	for i: int in range(8):
		var lc: Vector3 = local_corners[i]
		world_corners[i] = xform * lc
		var corner_dir: Vector3 = Vector3(signf(lc.x), signf(lc.y), signf(lc.z)).normalized()
		smooth_normals[i] = (basis_n * corner_dir).normalized()
		colors[i] = top_c if lc.y > 0.0 else bot_c

	# Winding order matches Godot outward-facing CW front faces (edge2.cross(edge1) = outward normal).
	# Front (+Z): 4, 7, 6, 5
	_add_indexed_quad(world_corners, colors, smooth_normals, 4, 7, 6, 5)
	# Back (-Z): 1, 2, 3, 0
	_add_indexed_quad(world_corners, colors, smooth_normals, 1, 2, 3, 0)
	# Right (+X): 5, 6, 2, 1
	_add_indexed_quad(world_corners, colors, smooth_normals, 5, 6, 2, 1)
	# Left (-X): 0, 3, 7, 4
	_add_indexed_quad(world_corners, colors, smooth_normals, 0, 3, 7, 4)
	# Top (+Y): 3, 2, 6, 7
	_add_indexed_quad(world_corners, colors, smooth_normals, 3, 2, 6, 7)
	# Bottom (-Y): 0, 4, 5, 1
	_add_indexed_quad(world_corners, colors, smooth_normals, 0, 4, 5, 1)


func add_strut(
	start_pos: Vector3,
	end_pos: Vector3,
	thickness: float,
	color: Color,
	bottom_ao: float = 1.0
) -> void:
	var delta: Vector3 = end_pos - start_pos
	var seg_len: float = delta.length()
	if seg_len <= 1e-4 or thickness <= 0.0:
		return
	var y_axis: Vector3 = delta / seg_len
	var ref_up: Vector3 = Vector3.RIGHT if absf(y_axis.y) > 0.92 else Vector3.UP
	var x_axis: Vector3 = ref_up.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	var basis: Basis = Basis(x_axis, y_axis, z_axis)
	var mid: Vector3 = (start_pos + end_pos) * 0.5
	add_box_transformed(Transform3D(basis, mid), Vector3(thickness, seg_len, thickness), color, bottom_ao)


func add_cylinder(
	center: Vector3,
	radius_bottom: float,
	radius_top: float,
	height: float,
	segments: int,
	color: Color,
	bottom_ao: float = 1.0
) -> void:
	var seg_count: int = clampi(segments, 4, 32)
	var half_h: float = height * 0.5
	var top_c: Color = color
	var bot_c: Color = Color(color.r * bottom_ao, color.g * bottom_ao, color.b * bottom_ao, color.a)
	var top_center: Vector3 = center + Vector3(0.0, half_h, 0.0)
	var bot_center: Vector3 = center + Vector3(0.0, -half_h, 0.0)

	for i: int in range(seg_count):
		var a0: float = TAU * float(i) / float(seg_count)
		var a1: float = TAU * float((i + 1) % seg_count) / float(seg_count)
		var d0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var d1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))

		var b0: Vector3 = bot_center + d0 * radius_bottom
		var b1: Vector3 = bot_center + d1 * radius_bottom
		var t0: Vector3 = top_center + d0 * radius_top
		var t1: Vector3 = top_center + d1 * radius_top

		var sn_b0: Vector3 = (d0 + Vector3(0.0, -0.35, 0.0)).normalized()
		var sn_b1: Vector3 = (d1 + Vector3(0.0, -0.35, 0.0)).normalized()
		var sn_t0: Vector3 = (d0 + Vector3(0.0, 0.35, 0.0)).normalized()
		var sn_t1: Vector3 = (d1 + Vector3(0.0, 0.35, 0.0)).normalized()

		# Outward wall quad (CW viewed from outside -> outward radial normal)
		add_quad(b1, t1, t0, b0, bot_c, top_c, top_c, bot_c, sn_b1, sn_t1, sn_t0, sn_b0)
		# Top cap (+Y normal)
		add_triangle(top_center, t0, t1, top_c, top_c, top_c, Vector3.UP, sn_t0, sn_t1)
		# Bottom cap (-Y normal)
		add_triangle(bot_center, b1, b0, bot_c, bot_c, bot_c, Vector3.DOWN, sn_b1, sn_b0)


func add_ring_torus(
	center: Vector3,
	major_radius: float,
	tube_radius: float,
	major_segments: int,
	tube_segments: int,
	color: Color
) -> float:
	var maj_n: int = clampi(major_segments, 8, 32)
	var tub_n: int = clampi(tube_segments, 4, 12)
	var max_y: float = -INF

	for i: int in range(maj_n):
		var a0: float = TAU * float(i) / float(maj_n)
		var a1: float = TAU * float((i + 1) % maj_n) / float(maj_n)
		var r0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var r1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		var c0: Vector3 = center + r0 * major_radius
		var c1: Vector3 = center + r1 * major_radius

		for j: int in range(tub_n):
			var b0: float = TAU * float(j) / float(tub_n)
			var b1: float = TAU * float((j + 1) % tub_n) / float(tub_n)

			var n00: Vector3 = (r0 * cos(b0) + Vector3.UP * sin(b0)).normalized()
			var n01: Vector3 = (r0 * cos(b1) + Vector3.UP * sin(b1)).normalized()
			var n10: Vector3 = (r1 * cos(b0) + Vector3.UP * sin(b0)).normalized()
			var n11: Vector3 = (r1 * cos(b1) + Vector3.UP * sin(b1)).normalized()

			var p00: Vector3 = c0 + n00 * tube_radius
			var p01: Vector3 = c0 + n01 * tube_radius
			var p10: Vector3 = c1 + n10 * tube_radius
			var p11: Vector3 = c1 + n11 * tube_radius

			max_y = maxf(max_y, maxf(maxf(p00.y, p01.y), maxf(p10.y, p11.y)))
			add_quad(p10, p11, p01, p00, color, color, color, color, n10, n11, n01, n00)

	return max_y


func add_floor_strip(
	start_xz: Vector2,
	end_xz: Vector2,
	width: float,
	y_level: float,
	base_color: Color,
	rng: RandomNumberGenerator,
	wear_amount: float = 0.08,
	subdivisions: int = 6
) -> void:
	var delta: Vector2 = end_xz - start_xz
	if delta.length_squared() <= 1e-6 or width <= 0.0:
		return
	var steps: int = clampi(subdivisions, 1, 32)
	var dir: Vector2 = delta.normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x) * (width * 0.5)

	var prev_a: Vector3 = Vector3(start_xz.x - perp.x, y_level, start_xz.y - perp.y)
	var prev_b: Vector3 = Vector3(start_xz.x + perp.x, y_level, start_xz.y + perp.y)
	var prev_c: Color = _apply_wear(base_color, rng, wear_amount)

	for i: int in range(1, steps + 1):
		var t: float = float(i) / float(steps)
		var pt: Vector2 = start_xz.lerp(end_xz, t)
		var curr_a: Vector3 = Vector3(pt.x - perp.x, y_level, pt.y - perp.y)
		var curr_b: Vector3 = Vector3(pt.x + perp.x, y_level, pt.y + perp.y)
		var curr_c: Color = _apply_wear(base_color, rng, wear_amount)

		# Upward-facing quad (+Y normal)
		add_quad(prev_a, curr_a, curr_b, prev_b, prev_c, curr_c, curr_c, prev_c, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
		prev_a = curr_a
		prev_b = curr_b
		prev_c = curr_c


func add_floor_arc(
	center_xz: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float,
	width: float,
	segments: int,
	y_level: float,
	base_color: Color,
	rng: RandomNumberGenerator,
	wear_amount: float = 0.08
) -> void:
	var seg_count: int = clampi(segments, 4, 64)
	var r_in: float = maxf(0.02, radius - width * 0.5)
	var r_out: float = radius + width * 0.5

	var prev_angle: float = start_angle
	var prev_dir: Vector2 = Vector2(cos(prev_angle), sin(prev_angle))
	var prev_in: Vector3 = Vector3(center_xz.x + prev_dir.x * r_in, y_level, center_xz.y + prev_dir.y * r_in)
	var prev_out: Vector3 = Vector3(center_xz.x + prev_dir.x * r_out, y_level, center_xz.y + prev_dir.y * r_out)
	var prev_c: Color = _apply_wear(base_color, rng, wear_amount)

	for i: int in range(1, seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var angle: float = lerpf(start_angle, end_angle, t)
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var curr_in: Vector3 = Vector3(center_xz.x + dir.x * r_in, y_level, center_xz.y + dir.y * r_in)
		var curr_out: Vector3 = Vector3(center_xz.x + dir.x * r_out, y_level, center_xz.y + dir.y * r_out)
		var curr_c: Color = _apply_wear(base_color, rng, wear_amount)

		if end_angle >= start_angle:
			add_quad(prev_in, prev_out, curr_out, curr_in, prev_c, prev_c, curr_c, curr_c, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
		else:
			add_quad(prev_out, prev_in, curr_in, curr_out, prev_c, prev_c, curr_c, curr_c, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)

		prev_in = curr_in
		prev_out = curr_out
		prev_c = curr_c


static func tint_ao(color: Color, ao_factor: float) -> Color:
	var f: float = clampf(ao_factor, 0.15, 1.2)
	return Color(
		clampf(color.r * f, 0.0, 1.0),
		clampf(color.g * f, 0.0, 1.0),
		clampf(color.b * f, 0.0, 1.0),
		color.a
	)


static func accent_masked(ao_brightness: float) -> Color:
	var b: float = clampf(ao_brightness, 0.2, 1.0)
	return Color(b, b, b, 0.0)


static func _apply_wear(color: Color, rng: RandomNumberGenerator, wear_amount: float) -> Color:
	if wear_amount <= 0.0 or rng == null:
		return color
	var factor: float = 1.0 - rng.randf_range(0.0, wear_amount)
	return Color(
		clampf(color.r * factor, 0.0, 1.0),
		clampf(color.g * factor, 0.0, 1.0),
		clampf(color.b * factor, 0.0, 1.0),
		color.a
	)


func _add_indexed_quad(
	corners: PackedVector3Array,
	colors: PackedColorArray,
	normals: PackedVector3Array,
	i0: int,
	i1: int,
	i2: int,
	i3: int
) -> void:
	add_quad(
		corners[i0],
		corners[i1],
		corners[i2],
		corners[i3],
		colors[i0],
		colors[i1],
		colors[i2],
		colors[i3],
		normals[i0],
		normals[i1],
		normals[i2],
		normals[i3]
	)


func _emit_vertex(pos: Vector3, face_normal: Vector3, color: Color, smooth_normal: Vector3) -> void:
	_st.set_normal(face_normal)
	_st.set_color(color)
	_st.set_uv(Vector2(smooth_normal.x, smooth_normal.y))
	_st.set_uv2(Vector2(smooth_normal.z, 0.0))
	_st.add_vertex(pos)

extends Node3D
## The arena: a bowl (height K r^2) with a rim round it, on a table, under a
## camera looking down at an angle (orthographic: nearly isometric) - in a
## fight it follows the tops, zooming in the closer together they are (only
## so far). Sparks where tops clash.

const Data = preload("res://scripts/data.gd")

var camera: Camera3D
const PITCH := 52.0
const FULL_VIEW := 24.0  # the camera's height of view: the whole bowl
const CLOSEST := 13.0  # ...zoomed in as far as it goes
const MARGIN := 2.4  # room round the tops it follows
var _view := FULL_VIEW
var _center := Vector2.ZERO
var _sparks: Array = []  # [MeshInstance3D, velocity, life]
var _spark_mat: StandardMaterial3D


func build() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FULL_VIEW
	camera.rotation_degrees = Vector3(-PITCH, 0, 0)
	_place_camera()
	camera.far = 120.0
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, -30, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.05, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.68, 0.7)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# the table
	var table := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(60, 1, 60)
	table.mesh = tm
	table.position = Vector3(0, -0.9, 0)
	table.material_override = PixelTex.material(PixelTex.wood(Color(0.3, 0.19, 0.12), 3), "world")
	add_child(table)
	_solid(table, BoxShape3D.new(), tm.size)
	# the bowl: rings of the surface out to the rim
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 20
	var segs := 48
	for i in rings:
		for j in segs:
			var r0: float = Data.ARENA_R * i / rings
			var r1: float = Data.ARENA_R * (i + 1) / rings
			var a0 := TAU * j / segs
			var a1 := TAU * (j + 1) / segs
			var q := [_pt(r0, a0), _pt(r1, a0), _pt(r1, a1), _pt(r0, a1)]
			# bands round it, darker towards the middle: the slope reads
			var shade: float = 0.62 + 0.38 * float(i) / rings - (0.06 if (i / 2) % 2 == 0 else 0.0)
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(shade, shade, shade))
				st.set_uv(Vector2(q[k].x, q[k].z) * 0.25)
				st.add_vertex(q[k])
	st.generate_normals()
	var bowl := MeshInstance3D.new()
	bowl.mesh = st.commit()
	var bowl_mat := PixelTex.material(_bowl_texture())
	bowl_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bowl_mat.vertex_color_use_as_albedo = true
	bowl.material_override = bowl_mat
	add_child(bowl)
	var faces := bowl.mesh.get_faces()  # its triangles face down: turned over to be solid from above
	for k in range(0, faces.size(), 3):
		var tmp := faces[k + 1]
		faces[k + 1] = faces[k + 2]
		faces[k + 2] = tmp
	var bowl_shape := ConcavePolygonShape3D.new()
	bowl_shape.set_faces(faces)
	_solid(bowl, bowl_shape)
	# its outside, down to the table
	var side := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = Data.ARENA_R + 0.35
	sm.bottom_radius = Data.ARENA_R + 0.7
	sm.height = Data.bowl_height(Data.ARENA_R) + 0.4
	sm.cap_top = false  # (open: the bowl's inside shows)
	side.mesh = sm
	side.position = Vector3(0, sm.height * 0.5 - 0.4, 0)
	var side_mat := StandardMaterial3D.new()
	side_mat.albedo_color = Color(0.22, 0.24, 0.3)
	side.material_override = side_mat
	add_child(side)
	_solid(side, sm.create_trimesh_shape())
	# the rim
	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = Data.ARENA_R - 0.05
	rm.outer_radius = Data.ARENA_R + 0.4
	rim.mesh = rm
	rim.position = Vector3(0, Data.bowl_height(Data.ARENA_R) + 0.02, 0)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.85, 0.3, 0.25)
	rim.material_override = rim_mat
	add_child(rim)
	_solid(rim, rm.create_trimesh_shape())
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.albedo_color = Color(1.0, 0.85, 0.4)
	_spark_mat.emission_enabled = true
	_spark_mat.emission = Color(1.0, 0.7, 0.2)
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


## The camera on the whole bowl (eased there).
func view_all(dt: float) -> void:
	_ease(Vector2.ZERO, FULL_VIEW, dt)


## The camera on these points (the tops): as close as fits them all with some
## room round, no closer than CLOSEST; the closer in, the more it centres on
## them rather than the bowl.
func view_points(points: Array, dt: float) -> void:
	if points.is_empty():
		view_all(dt)
		return
	var lo: Vector2 = points[0]
	var hi: Vector2 = points[0]
	for q in points:
		lo = lo.min(q)
		hi = hi.max(q)
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(1.0, vp.y)
	var wide := (hi.x - lo.x) + MARGIN * 2.0
	var deep := (hi.y - lo.y) * sin(deg_to_rad(PITCH)) + MARGIN * 2.0
	var want := clampf(maxf(wide / aspect, deep), CLOSEST, FULL_VIEW)
	var k := (want - CLOSEST) / (FULL_VIEW - CLOSEST)  # 1: all of the bowl
	_ease(((lo + hi) * 0.5).lerp(Vector2.ZERO, k), want, dt)


func _ease(center: Vector2, view: float, dt: float) -> void:
	var a := 1.0 - exp(-dt * 2.5)
	_view = lerpf(_view, view, a)
	_center = _center.lerp(center, a)
	_place_camera()


## The camera on a point, at a height of view (eased there).
func view_at(center: Vector2, view: float, dt: float) -> void:
	_ease(center, view, dt)


## Straight to the whole bowl (no easing).
func snap_all() -> void:
	_view = FULL_VIEW
	_center = Vector2.ZERO
	_place_camera()


func _place_camera() -> void:
	camera.size = _view
	camera.position = Vector3(_center.x, 0, _center.y) + camera.basis.z * 40.0 + Vector3(0, 0.6, 0)


func _pt(r: float, a: float) -> Vector3:
	return Vector3(cos(a) * r, Data.bowl_height(r), sin(a) * r)


## Something solid for the fallen tops (a static body of its shape on it).
func _solid(on: MeshInstance3D, shape: Shape3D, box := Vector3.ZERO) -> void:
	if shape is BoxShape3D:
		shape.size = box
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	sb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	on.add_child(sb)


## The bowl's surface: pale speckled plastic with a darker ring every metre.
func _bowl_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var base := Color(0.55, 0.62, 0.74)
	for y in 64:
		for x in 64:
			var c := base
			var roll := rng.randf()
			if roll < 0.1:
				c = base.darkened(0.08)
			elif roll < 0.14:
				c = base.lightened(0.06)
			img.set_pixel(x, y, c)
	return PixelTex.texture(img)


## Sparks flying out from a clash at a point, as many as it was hard.
func sparks(at: Vector3, hard: float) -> void:
	for k in clampi(int(hard * 3.0), 3, 14):
		var mi := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.045
		bm.height = 0.09
		bm.radial_segments = 6
		bm.rings = 3
		mi.mesh = bm
		mi.material_override = _spark_mat
		mi.position = at + Vector3(0, 0.35, 0)
		add_child(mi)
		var dir := Vector3(randf_range(-1, 1), randf_range(0.4, 1.4), randf_range(-1, 1)).normalized()
		_sparks.append([mi, dir * randf_range(2.0, 5.0), randf_range(0.25, 0.5)])


func _process(dt: float) -> void:
	for s in _sparks:
		s[1].y -= Data.GRAVITY * dt
		s[0].position += s[1] * dt
		s[2] -= dt
		if s[2] <= 0.0:
			s[0].queue_free()
	_sparks = _sparks.filter(func(s): return s[2] > 0.0)

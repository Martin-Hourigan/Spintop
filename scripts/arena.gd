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
var ps1 := false  # ROBOT PIT's look: a grimy steel deck, hazard stripes, a concrete floor, fog; lit per vertex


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
	if ps1:
		env.background_color = Color(0.05, 0.06, 0.05)
		env.fog_enabled = true
		env.fog_light_color = Color(0.12, 0.14, 0.12)
		env.fog_density = 0.025
		env.ambient_light_color = Color(0.62, 0.66, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# the table
	var table := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(60, 1, 60)
	table.mesh = tm
	table.position = Vector3(0, -0.9, 0)
	table.material_override = PixelTex.material(PixelTex.wood(Color(0.3, 0.19, 0.12), 3), "world") if not ps1 else _ps1_mat(_concrete(), "world")
	add_child(table)
	_solid(table, BoxShape3D.new(), tm.size)
	# the bowl: rings of the surface out to the rim
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 20 if not ps1 else 12
	var segs := 48 if not ps1 else 24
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
	var bowl_mat := PixelTex.material(_bowl_texture()) if not ps1 else _ps1_mat(_deck())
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
	side.material_override = side_mat if not ps1 else _ps1_mat(_deck(Color(0.3, 0.3, 0.28)), "world")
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
	rim.material_override = rim_mat if not ps1 else _ps1_mat(_hazard())
	if ps1:
		rm.rings = 32
		rm.ring_segments = 6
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


## ROBOT PIT's look: a pixel texture, no smoothing, lit per vertex.
func _ps1_mat(tex: Texture2D, mapping := "uv") -> StandardMaterial3D:
	var m := PixelTex.material(tex, mapping)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	return m


## A steel deck: plates with seams and rivets, scuffs, rust blooms, oil.
func _deck(base := Color(0.66, 0.68, 0.64)) -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for y in n:
		for x in n:
			var c := base.darkened(rng.randf_range(-0.06, 0.1))
			if x % 16 == 0 or y % 16 == 0:
				c = base.darkened(0.45)
			elif x % 16 == 1 or y % 16 == 1:
				c = base.lightened(0.12)
			img.set_pixel(x, y, c)
	for c in [Vector2i(3, 3), Vector2i(13, 3), Vector2i(3, 13), Vector2i(13, 13), Vector2i(19, 19), Vector2i(29, 19), Vector2i(19, 29), Vector2i(29, 29)]:
		img.set_pixel(c.x, c.y, base.lightened(0.3))
		img.set_pixel(c.x + 1, c.y + 1, base.darkened(0.4))
	for k in 4:  # rust
		var at := Vector2i(rng.randi() % n, rng.randi() % n)
		for i in 10:
			var q := at + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
			img.set_pixel(posmod(q.x, n), posmod(q.y, n), Color(0.5, 0.3, 0.18).darkened(rng.randf() * 0.3))
	for k in 3:  # oil
		var at2 := Vector2i(rng.randi() % n, rng.randi() % n)
		for i in 6:
			var q2 := at2 + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-1, 1))
			img.set_pixel(posmod(q2.x, n), posmod(q2.y, n), base.darkened(0.55))
	return PixelTex.texture(img)


## The rim: hazard stripes, chipped.
func _hazard() -> ImageTexture:
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in n:
		for x in n:
			var c := Color(0.88, 0.68, 0.2) if ((x + y) / 4) % 2 == 0 else Color(0.16, 0.15, 0.14)
			if rng.randf() < 0.08:
				c = Color(0.5, 0.48, 0.45)
			img.set_pixel(x, y, c.darkened(rng.randf() * 0.1))
	return PixelTex.texture(img)


## The floor round it: stained concrete with cracks.
func _concrete() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var base := Color(0.27, 0.27, 0.26)
	for y in n:
		for x in n:
			img.set_pixel(x, y, base.darkened(rng.randf_range(-0.08, 0.12)))
	for k in 1:
		var at := Vector2i(rng.randi() % n, rng.randi() % n)
		for i in 7:
			at += Vector2i(rng.randi_range(-1, 1), 1)
			img.set_pixel(posmod(at.x, n), posmod(at.y, n), base.darkened(0.5))
	return PixelTex.texture(img)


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

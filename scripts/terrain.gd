extends Node3D
## SWARM's arena: a big square of ground with hills, dips and valleys, made
## of flat triangles (angular - you can see which way's down), coloured by
## height (lower: darker), pits (holes - fall in and you're gone), walls round
## it. The camera follows you. Sparks where tops clash.
##
## The ground's height anywhere is the triangle there (so the tops ride the
## same slopes you see).

const Data = preload("res://scripts/data.gd")
const Shapes = preload("res://scripts/shapes.gd")

const HALF := 18.0  # it reaches this far from the middle each way
const CELL := 2.0  # a square of ground (two triangles)
const N := int(2.0 * HALF / CELL)
const PITCH := 52.0
const VIEW := 15.0  # the camera's height of view

var camera: Camera3D
var heights := []  # (N+1) x (N+1)
var pits := {}  # cells with no ground: Vector2i -> true
var pit_spots: Array = []  # [centre, radius]
var _sparks: Array = []
var _spark_mat: StandardMaterial3D
var _center := Vector2.ZERO


func build(seed_value: int, pit_count := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# the shape of the ground: hills and dips (soft bumps), higher towards the walls
	var bumps := []
	for k in 14:
		var at := Vector2(rng.randf_range(-HALF + 2, HALF - 2), rng.randf_range(-HALF + 2, HALF - 2))
		var amp := rng.randf_range(0.9, 2.2) * (1.0 if k % 2 == 0 else -1.0)
		bumps.append([at, amp, rng.randf_range(2.5, 4.5)])
	for k in pit_count:  # pits (none for now), away from the middle and the walls
		var at := Vector2.ZERO
		for tries in 50:
			at = Vector2(rng.randf_range(-HALF + 4, HALF - 4), rng.randf_range(-HALF + 4, HALF - 4))
			if at.length() > 6.0:
				break
		pit_spots.append([at, rng.randf_range(1.6, 2.4)])
	heights.clear()
	for i in N + 1:
		var row := []
		for j in N + 1:
			var q := Vector2(-HALF + i * CELL, -HALF + j * CELL)
			var h := 0.0
			for b in bumps:
				h += b[1] * exp(-q.distance_squared_to(b[0]) / (2.0 * b[2] * b[2]))
			var edge := maxf(absf(q.x), absf(q.y)) / HALF
			h += pow(edge, 4.0) * 1.6  # rising to the walls
			if q.length() < 5.0:
				h *= clampf((q.length() - 2.5) / 2.5, 0.0, 1.0)  # flat in the middle, to start on
			row.append(snappedf(h, 0.05))
		heights.append(row)
	for i in N:
		for j in N:
			var c := _cell_center(i, j)
			for pt in pit_spots:
				if c.distance_to(pt[0]) < pt[1]:
					pits[Vector2i(i, j)] = true
	_build_world()


func _cell_center(i: int, j: int) -> Vector2:
	return Vector2(-HALF + (i + 0.5) * CELL, -HALF + (j + 0.5) * CELL)


func _h(i: int, j: int) -> float:
	return heights[clampi(i, 0, N)][clampi(j, 0, N)]


## The cell a point's in, and where in it (0-1 each way).
func _cell(q: Vector2) -> Array:
	var fx := clampf((q.x + HALF) / CELL, 0.0, N - 0.0001)
	var fz := clampf((q.y + HALF) / CELL, 0.0, N - 0.0001)
	var i := int(fx)
	var j := int(fz)
	return [i, j, fx - i, fz - j]


func height(q: Vector2) -> float:
	var c := _cell(q)
	var i: int = c[0]
	var j: int = c[1]
	var u: float = c[2]
	var w: float = c[3]
	if u + w <= 1.0:
		return _h(i, j) + (_h(i + 1, j) - _h(i, j)) * u + (_h(i, j + 1) - _h(i, j)) * w
	return _h(i + 1, j + 1) + (_h(i, j + 1) - _h(i + 1, j + 1)) * (1.0 - u) + (_h(i + 1, j) - _h(i + 1, j + 1)) * (1.0 - w)


## How much it rises a metre along x and along z there (the triangle's slope).
func slope(q: Vector2) -> Vector2:
	var c := _cell(q)
	var i: int = c[0]
	var j: int = c[1]
	if c[2] + c[3] <= 1.0:
		return Vector2(_h(i + 1, j) - _h(i, j), _h(i, j + 1) - _h(i, j)) / CELL
	return Vector2(_h(i + 1, j + 1) - _h(i, j + 1), _h(i + 1, j + 1) - _h(i + 1, j)) / CELL


func in_pit(q: Vector2) -> bool:
	var c := _cell(q)
	return pits.has(Vector2i(c[0], c[1]))


func inside(q: Vector2, by: float) -> bool:
	return absf(q.x) < HALF - by and absf(q.y) < HALF - by


## A point kept inside the walls.
func keep_in(q: Vector2, by: float) -> Vector2:
	return Vector2(clampf(q.x, -HALF + by, HALF - by), clampf(q.y, -HALF + by, HALF - by))


func _build_world() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VIEW
	camera.rotation_degrees = Vector3(-PITCH, 0, 0)
	camera.far = 160.0
	add_child(camera)
	follow(Vector2.ZERO, 1.0)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.04, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.ambient_light_energy = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# the ground: flat triangles, coloured by height (bands), none over the pits
	var lo := INF
	var hi := -INF
	for row in heights:
		for h in row:
			lo = minf(lo, h)
			hi = maxf(hi, h)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deep := Color(0.12, 0.2, 0.36)  # low: deep blue; middling: green-grey; high: sand
	var middle := Color(0.42, 0.58, 0.55)
	var high := Color(0.9, 0.85, 0.68)
	for i in N:
		for j in N:
			if pits.has(Vector2i(i, j)):
				continue
			var v00 := Vector3(-HALF + i * CELL, _h(i, j), -HALF + j * CELL)
			var v10 := Vector3(-HALF + (i + 1) * CELL, _h(i + 1, j), -HALF + j * CELL)
			var v01 := Vector3(-HALF + i * CELL, _h(i, j + 1), -HALF + (j + 1) * CELL)
			var v11 := Vector3(-HALF + (i + 1) * CELL, _h(i + 1, j + 1), -HALF + (j + 1) * CELL)
			for tri in [[v00, v10, v01], [v11, v01, v10]]:
				var mid: float = (tri[0].y + tri[1].y + tri[2].y) / 3.0
				var k := snappedf((mid - lo) / maxf(0.01, hi - lo), 0.125)  # in bands
				var col := deep.lerp(middle, k * 2.0) if k < 0.5 else middle.lerp(high, (k - 0.5) * 2.0)
				if (i + j) % 2 == 0:
					col = col.darkened(0.04)
				Shapes.tri(st, tri[0], tri[1], tri[2], col, Vector3.UP)
	var mesh := st.commit()
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	var gm := StandardMaterial3D.new()
	gm.vertex_color_use_as_albedo = true
	gm.roughness = 0.85
	ground.material_override = gm
	add_child(ground)
	var shape := ConcavePolygonShape3D.new()  # the same triangles, solid (for the fallen tops)
	shape.set_faces(mesh.get_faces())
	_solid(shape, Transform3D.IDENTITY)
	# the pits: dark shafts down
	for pt in pit_spots:
		var shaft := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = pt[1] + 0.6
		cm.bottom_radius = pt[1] * 0.6
		cm.height = 8.0
		shaft.mesh = cm
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.02, 0.02, 0.03)
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		shaft.material_override = sm
		shaft.position = Vector3(pt[0].x, height(pt[0]) - 4.6, pt[0].y)
		add_child(shaft)
	# the walls
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.85, 0.32, 0.26)
	for side in 4:
		var long := 2.0 * HALF + 2.0
		var box := BoxMesh.new()
		box.size = Vector3(long, hi - lo + 4.0, 1.0) if side < 2 else Vector3(1.0, hi - lo + 4.0, long)
		var wall := MeshInstance3D.new()
		wall.mesh = box
		wall.material_override = wall_mat
		var y := lo - 3.0 + box.size.y * 0.5 + 0.9
		var pos: Vector3 = [Vector3(0, y, -HALF - 0.5), Vector3(0, y, HALF + 0.5), Vector3(-HALF - 0.5, y, 0), Vector3(HALF + 0.5, y, 0)][side]
		wall.position = pos
		add_child(wall)
		var bs := BoxShape3D.new()
		bs.size = box.size
		_solid(bs, Transform3D(Basis.IDENTITY, pos))
	# under it all: a dark floor far down (what you see down the pits)
	var under := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	under.mesh = pm
	var um := StandardMaterial3D.new()
	um.albedo_color = Color(0.02, 0.02, 0.03)
	um.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	under.material_override = um
	under.position = Vector3(0, lo - 9.0, 0)
	add_child(under)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.albedo_color = Color(1.0, 0.85, 0.4)
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _solid(shape: Shape3D, at: Transform3D) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	sb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = at
	sb.add_child(cs)
	add_child(sb)


## The camera eased onto a point (you).
func follow(q: Vector2, dt: float) -> void:
	_center = _center.lerp(q, 1.0 - exp(-dt * 4.0))
	var y := height(_center)
	camera.position = Vector3(_center.x, y, _center.y) + camera.basis.z * 40.0 + Vector3(0, 0.6, 0)


## Sparks flying out from a clash at a point, as many as it was hard.
func sparks(at: Vector3, hard: float) -> void:
	for k in clampi(int(hard * 3.0), 3, 12):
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

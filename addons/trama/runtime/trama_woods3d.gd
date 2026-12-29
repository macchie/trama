@tool
class_name TramaWoods3D
extends SubViewportContainer
## A real-3D forest layer for the "woods" mood (forest / campfire / horror),
## shown by TramaBackground instead of the raymarched shader. A Camera3D drifts
## through a procedurally scattered grove of code-generated low-poly trees
## (one MultiMeshInstance3D), lit by a directional light with Godot's own
## ambient occlusion (SSAO) and depth fog. The mood's three colours drive the
## trees, ground, sky, sunlight and fog, so every woods mood looks different.

var _vp: SubViewport
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _ground_mat: StandardMaterial3D
var _trunk_mat: StandardMaterial3D
var _leaf_mat: StandardMaterial3D
var _grove: MultiMeshInstance3D
var _tree_mesh: ArrayMesh
var _t := 0.0
var _speed := 0.03
var _built := false


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.msaa_3d = Viewport.MSAA_4X  # real edge antialiasing on the meshes
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_build_world()


func _build_world() -> void:
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.far = 140.0
	_cam.current = true
	_vp.add_child(_cam)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-34.0, 42.0, 0.0)
	_sun.light_energy = 1.15
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 80.0
	_vp.add_child(_sun)

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_energy = 0.5
	_env.ssao_enabled = true
	_env.ssao_radius = 0.7
	_env.ssao_intensity = 2.2
	_env.fog_enabled = true
	_env.fog_density = 0.035
	_env.fog_aerial_perspective = 0.4
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)

	_ground_mat = StandardMaterial3D.new()
	_ground_mat.roughness = 1.0
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(280.0, 280.0)
	ground.mesh = pm
	ground.material_override = _ground_mat
	_vp.add_child(ground)

	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.roughness = 1.0
	_leaf_mat = StandardMaterial3D.new()
	_leaf_mat.roughness = 0.95
	_tree_mesh = _make_tree()
	_tree_mesh.surface_set_material(0, _trunk_mat)
	_tree_mesh.surface_set_material(1, _leaf_mat)

	_grove = MultiMeshInstance3D.new()
	_grove.multimesh = _scatter(1, 240)
	_vp.add_child(_grove)
	_built = true


## A low-poly tree: a tapered trunk (surface 0) and three stacked cones of
## foliage (surface 1), so the two can take different colours.
func _make_tree() -> ArrayMesh:
	var m := ArrayMesh.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.09
	trunk.bottom_radius = 0.17
	trunk.height = 1.8
	trunk.radial_segments = 6
	trunk.rings = 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0.0, 0.9, 0.0)))
	st.generate_normals()
	st.commit(m)

	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ys := [1.55, 2.25, 2.85]
	var radii := [1.05, 0.78, 0.5]
	var hts := [1.2, 1.0, 0.8]
	for i in 3:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = radii[i]
		cone.height = hts[i]
		cone.radial_segments = 8
		cone.rings = 1
		st2.append_from(cone, 0, Transform3D(Basis(), Vector3(0.0, ys[i], 0.0)))
	st2.generate_normals()
	st2.commit(m)
	return m


## Seeded scatter over a disk, leaving a small clearing around the camera.
func _scatter(seed: int, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tree_mesh
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		var r := sqrt(rng.randf()) * 48.0 + 4.0
		var ang := rng.randf() * TAU
		var pos := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var yaw := rng.randf() * TAU
		var s := rng.randf_range(0.7, 1.7)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3(0.0, 0.0, 1.0), rng.randf_range(-0.08, 0.08))
		basis = basis.scaled(Vector3(s, s * rng.randf_range(0.9, 1.4), s))
		mm.set_instance_transform(i, Transform3D(basis, pos))
	return mm


## Recolours the whole scene from the mood's dark/mid/light colours.
func apply_mood(bg: Dictionary) -> void:
	if not _built:
		return
	var a: Color = bg.get("a", Color.BLACK)
	var b: Color = bg.get("b", Color(0.2, 0.4, 0.2))
	var c: Color = bg.get("c", Color.WHITE)
	_speed = float(bg.get("speed", 0.03))
	_trunk_mat.albedo_color = a.lerp(b, 0.35).darkened(0.15)
	_leaf_mat.albedo_color = b
	_ground_mat.albedo_color = a.lerp(b, 0.25).darkened(0.25)
	_sun.light_color = c.lerp(Color.WHITE, 0.3)
	_env.background_color = a.lerp(b, 0.55)
	_env.ambient_light_color = a.lerp(b, 0.4)
	_env.fog_light_color = b.lerp(c, 0.35)


func set_quality(scale: float) -> void:
	stretch_shrink = 2 if scale <= 0.6 else 1


func _process(delta: float) -> void:
	if not visible or _cam == null:
		return
	_t += delta
	var yaw := _t * (_speed * 4.0 + 0.05)
	_cam.position = Vector3(sin(_t * 0.05) * 2.5, 2.0 + sin(_t * 0.4) * 0.15, cos(_t * 0.05) * 2.5)
	_cam.rotation = Vector3(deg_to_rad(-6.0), yaw, 0.0)

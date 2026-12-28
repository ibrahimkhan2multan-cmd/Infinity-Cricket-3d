extends Node3D
const Mat = preload("res://scripts/match/mat.gd")
const Physics = preload("res://scripts/core/physics.gd")

var stumps: Array[Node3D] = []   # [striker end, bowler end]

func build(night: bool, quality: int, weather := 0) -> void:
	_sky(night, quality, weather)
	if weather == 2:
		_rain(quality)
	var ground := PlaneMesh.new()
	ground.size = Vector2(240, 240)
	var g := Mat.node(self, ground, Color.WHITE, Vector3.ZERO, false)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float stripe = step(0.5, fract(w.z / 9.0));
	float r = length(w.xz);
	vec3 grass = mix(vec3(0.07, 0.25, 0.06), vec3(0.095, 0.31, 0.08), stripe);
	float ring = 1.0 - step(0.12, abs(r - 27.4));
	ALBEDO = r > 67.0 ? vec3(0.09, 0.1, 0.13) : mix(grass, vec3(0.8), ring * step(0.5, fract(atan(w.x, w.z) * 30.0)));
	ROUGHNESS = 0.95;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	g.material_override = sm
	Mat.node(self, Mat.box(Vector3(3.05, 0.02, 23.5)), Color("9c8058"), Vector3(0, 0.0, 0), false)
	var white := Color("f2f2ea")
	for end in [-1.0, 1.0]:
		var z: float = end * Physics.HALF_PITCH
		for line in [z, z - end * 1.22]:
			Mat.node(self, Mat.box(Vector3(2.64, 0.005, 0.05)), white, Vector3(0, 0.013, line), false)
		var set_of_stumps := Node3D.new()
		set_of_stumps.position = Vector3(0, 0, z)
		add_child(set_of_stumps)
		for x in [-0.095, 0.0, 0.095]:
			Mat.node(set_of_stumps, Mat.cyl(0.019, 0.71, -1.0, 8), Color("f0d9a0"), Vector3(x, 0.355, 0))
		for x in [-0.048, 0.048]:
			Mat.node(set_of_stumps, Mat.box(Vector3(0.1, 0.025, 0.025)), Color("c0222b"), Vector3(x, 0.72, 0))
		stumps.append(set_of_stumps)
	var rope := TorusMesh.new()
	rope.inner_radius = Physics.BOUNDARY - 0.15
	rope.outer_radius = Physics.BOUNDARY + 0.15
	rope.rings = 96
	rope.ring_segments = 6
	Mat.node(self, rope, white, Vector3(0, 0.05, 0), false)
	_boards()
	_stands(quality)
	_floodlights(night)

## end 0 is the striker's (keeper's) end, 1 the bowler's.
func break_stumps(broken: bool, end := 0) -> void:
	var i := 0
	for part in stumps[end].get_children():
		var rest := Vector3([-0.095, 0.0, 0.095, -0.048, 0.048][i], 0.355 if i < 3 else 0.72, 0)
		part.position = rest
		part.rotation = Vector3.ZERO
		if broken:
			part.rotation = Vector3(-0.5 - 0.25 * (i % 3), 0, (i - 2) * 0.3)
			part.position += Vector3((i - 2) * 0.08, 0.3 if i >= 3 else 0.0, -0.18 * (1 if end == 0 else -1))
		i += 1

## Light drizzle around the pitch. It changes the look, not the ball.
func _rain(quality: int) -> void:
	var p := CPUParticles3D.new()
	p.amount = [250, 600, 1100, 1800][quality]
	p.lifetime = 0.9
	p.preprocess = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(28, 0.5, 34)
	p.direction = Vector3(0.05, -1, 0)
	p.spread = 2.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 17.0
	p.initial_velocity_max = 21.0
	p.position.y = 17.0
	var drop := Mat.box(Vector3(0.012, 0.45, 0.012))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.8, 0.85, 1.0, 0.45)
	drop.material = m
	p.mesh = drop
	add_child(p)

func _sky(night: bool, quality: int, weather := 0) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0a1024") if night else Color("8fc2ee")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8894c0") if night else Color("cfe0f5")
	env.ambient_light_energy = 0.6 if night else 0.65
	if weather > 0:
		env.background_color = env.background_color.lerp(Color("4a5058") if night else Color("9aa4ae"), 0.8)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.75 if night else 1.05
	sun.light_color = Color("e6edff") if night else Color("fff1d6")
	sun.shadow_enabled = quality > 0 and weather == 0
	if weather > 0:
		sun.light_energy *= 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if quality == 3:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 80.0 if quality == 3 else 50.0
	add_child(sun)

func _boards() -> void:
	var colors := [Color("14467a"), Color("a3262e"), Color("d8a018")]
	for i in 48:
		var a := TAU * i / 48.0
		var p := Vector3(sin(a), 0, cos(a)) * 68.0
		var b := Mat.node(self, Mat.box(Vector3(8.6, 1.0, 0.2)), colors[i % 3], p + Vector3(0, 0.5, 0), false)
		b.rotation.y = a + PI
		if i % 4 == 0:
			var l := Label3D.new()
			l.text = "INFINITY CRICKET"
			l.font_size = 96
			l.pixel_size = 0.008
			l.position = p * 0.996 + Vector3(0, 0.5, 0)
			l.rotation.y = a + PI
			add_child(l)

func _stands(quality: int) -> void:
	for i in 32:
		var a := TAU * (i + 0.5) / 32.0
		var seg := Node3D.new()
		seg.position = Vector3(sin(a), 0, cos(a)) * 72.0
		seg.rotation.y = a + PI   # local +Z points at the pitch
		add_child(seg)
		for tier in 5:
			Mat.node(seg, Mat.box(Vector3(14.0, 1.4, 2.6)), Color("5a6072") if tier % 2 else Color("474d5e"),
				Vector3(0, 0.7 + tier * 1.4, -tier * 2.6), false)
		Mat.node(seg, Mat.box(Vector3(14.0, 0.3, 6.0)), Color("23283a"), Vector3(0, 11.5, -12.0), false)
	var count: int = [500, 1800, 3600, 7000][quality]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Mat.box(Vector3(0.55, 0.9, 0.4))
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in count:
		var a := rng.randf() * TAU
		var tier := rng.randi() % 5
		var p := Vector3(sin(a), 0, cos(a)) * (72.0 + tier * 2.6 - 0.6)
		p.y = 1.85 + tier * 1.4
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a), p))
		mm.set_instance_color(i, Color.from_hsv(rng.randf(), rng.randf_range(0.3, 0.8), rng.randf_range(0.5, 0.95)))
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	crowd.material_override = m
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowd)

func _floodlights(night: bool) -> void:
	for i in 4:
		var a := PI / 4 + i * PI / 2
		var p := Vector3(sin(a), 0, cos(a)) * 88.0
		Mat.node(self, Mat.cyl(0.6, 30.0), Color("8a8f99"), p + Vector3(0, 15, 0), false)
		var panel := Mat.node(self, Mat.box(Vector3(8, 4, 0.6)), Color.WHITE, p + Vector3(0, 31, 0), false)
		panel.rotation.y = a + PI
		if night:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color("fffbe0")
			panel.material_override = m

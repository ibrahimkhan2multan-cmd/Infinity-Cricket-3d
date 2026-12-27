extends RefCounted
static var _cache := {}

static func of(color: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s %.2f" % [color.to_html(), rough]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		_cache[key] = m
	return _cache[key]

static func node(parent: Node, mesh: Mesh, color: Color, pos := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = of(color)
	n.position = pos
	if not shadow:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func cyl(radius: float, height: float, top := -1.0, sides := 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top < 0 else top
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m

static func ball(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2
	m.radial_segments = 12
	m.rings = 6
	return m

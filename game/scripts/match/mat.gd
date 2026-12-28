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

## One part of a merged model: a primitive mesh, where it sits, and its colour.
static func part(mesh: PrimitiveMesh, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, scale := Vector3.ONE) -> Array:
	return [mesh, Transform3D(Basis.from_euler(rot).scaled_local(scale), pos), color]

static var _paint: StandardMaterial3D

## Joins parts into a single mesh so that each limb costs one draw call.
static func merged(parent: Node, parts: Array) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for p in parts:
		var arrays: Array = p[0].get_mesh_arrays()
		var place: Transform3D = p[1]
		var turn := place.basis.inverse().transposed()
		var first := vertices.size()
		for v in arrays[Mesh.ARRAY_VERTEX]:
			vertices.append(place * v)
			colors.append(p[2])
		for n in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((turn * n).normalized())
		for i in arrays[Mesh.ARRAY_INDEX]:
			indices.append(first + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.8
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _paint
	parent.add_child(n)
	return n

## Small helpers for building rounded characters out of simple meshes.
class_name Shapes

static func mat(c: Color, rough := 0.75, rim := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if rim > 0.0:
		m.rim_enabled = true
		m.rim = rim
	return m

static func _add(parent: Node3D, mesh: Mesh, m: Material, at: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func sphere(parent: Node3D, r: float, m: Material, at: Vector3, scl := Vector3.ONE, detail := 16) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = detail
	s.rings = maxi(4, detail / 2)
	return _add(parent, s, m, at, Vector3.ZERO, scl)

## A capsule standing on Y (rot turns it), height counted tip to tip.
static func capsule(parent: Node3D, r: float, h: float, m: Material, at: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0)
	c.radial_segments = 16
	c.rings = 4
	return _add(parent, c, m, at, rot, scl)

static func cylinder(parent: Node3D, r_bottom: float, r_top: float, h: float, m: Material, at: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, segments := 18) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = segments
	c.rings = 1
	return _add(parent, c, m, at, rot, scl)

static func box(parent: Node3D, size: Vector3, m: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, m, at, rot)

static func torus(parent: Node3D, inner: float, outer: float, m: Material, at: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 16
	t.ring_segments = 8
	return _add(parent, t, m, at, rot, scl)

## A box that narrows towards the top (a minifigure torso), centred on its middle.
static func frustum(parent: Node3D, bottom: Vector2, top: Vector2, h: float, m: Material, at: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0 := -h * 0.5
	var y1 := h * 0.5
	var b := [Vector3(-bottom.x, y0, -bottom.y), Vector3(bottom.x, y0, -bottom.y), Vector3(bottom.x, y0, bottom.y), Vector3(-bottom.x, y0, bottom.y)]
	var t := [Vector3(-top.x, y1, -top.y), Vector3(top.x, y1, -top.y), Vector3(top.x, y1, top.y), Vector3(-top.x, y1, top.y)]
	var quads := [[b[0], b[1], t[1], t[0]], [b[1], b[2], t[2], t[1]], [b[2], b[3], t[3], t[2]], [b[3], b[0], t[0], t[3]], [t[0], t[1], t[2], t[3]], [b[3], b[2], b[1], b[0]]]
	for q in quads:
		var n: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
		if n.dot(((q[0] + q[2]) * 0.5)) < 0.0: n = -n
		for i in [0, 1, 2, 0, 2, 3]:       # Godot's front faces wind clockwise
			st.set_normal(n)
			st.add_vertex(q[i])
	return _add(parent, st.commit(), m, at)

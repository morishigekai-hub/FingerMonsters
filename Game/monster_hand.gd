## A finger monster's arm and hand. The arm is a rubbery two-part tube with an elbow that bends
## outward; the hand is a mitten palm with three fingers and a thumb. Squeeze the grip and the fingers
## curl into a fist; the trigger curls the pointing finger.
class_name MonsterHand
extends Node3D

const PALM := Vector3(0.0045, 0.0028, 0.0052)   # half-sizes of the palm at hand_scale 1

var side := 1.0                     # -1 left hand, +1 right hand
var show_arm := true
var upper_len := 0.04               # shoulder to elbow
var lower_len := 0.04               # elbow to wrist (the arm stretches like rubber past this)
var hand_scale := 1.0
var thickness := 1.0                # arm thickness
var rubber := true                  # rubbery arms always bend a little; real-length arms (VR) bend like yours
var show_shoulder := true
var skin: StandardMaterial3D
var skin_light: StandardMaterial3D
var shoulder_ball: MeshInstance3D
var upper: MeshInstance3D
var elbow_ball: MeshInstance3D
var lower: MeshInstance3D
var wrist: Node3D
var fingers: Array = []             # {base, mid, thumb, index}
var curl := 0.0
var point_curl := 0.0
var turn := Quaternion.IDENTITY     # the hand's smoothed orientation
var posed := false

static func rubber_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.42
	m.metallic_specular = 0.6
	m.rim_enabled = true
	m.rim = 0.55
	m.rim_tint = 0.35
	return m

func setup(left: bool, color: Color, with_arm := true) -> void:
	side = -1.0 if left else 1.0
	show_arm = with_arm
	top_level = true
	skin = rubber_material(color)
	skin_light = rubber_material(color.lightened(0.14))
	if show_arm:
		shoulder_ball = _sphere(self, 0.0023, skin)
		upper = _tube(0.0022, 0.0019)
		elbow_ball = _sphere(self, 0.002, skin)
		lower = _tube(0.0019, 0.0016)
	wrist = Node3D.new()
	wrist.name = "Wrist"
	add_child(wrist)
	wrist.top_level = true
	var palm := _sphere(wrist, 1.0, skin_light)
	palm.scale = PALM
	# a cuff where the arm meets the hand
	var cuff := _sphere(wrist, 1.0, skin)
	cuff.scale = Vector3(0.0026, 0.0022, 0.0022)
	cuff.position = Vector3(0, 0.0002, 0.0042)
	# three fingers along the front edge (the middle one longest) and a thumb on the inner side
	# (the pointing finger is the one next to the thumb)
	for f in [[-0.0027, 0.0031, 0.0026], [0.0, 0.0036, 0.003], [0.0027, 0.0031, 0.0026]]:
		_finger(Vector3(f[0], 0.0, -0.0042), f[1], f[2], 0.00118, false, signf(f[0]) == -side)
	_finger(Vector3(-side * 0.0043, -0.0004, -0.0006), 0.0025, 0.0022, 0.00125, true, false)
	# the outer fingers lean out a little, like a mitten
	(fingers[0].base as Node3D).rotation.y = 0.12
	(fingers[2].base as Node3D).rotation.y = -0.12

func set_color(color: Color) -> void:
	skin.albedo_color = color
	skin_light.albedo_color = color.lightened(0.14)

func _sphere(parent: Node3D, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 10
	mi.mesh = s
	mi.material_override = m
	parent.add_child(mi)
	if parent == self: mi.top_level = true
	return mi

func _tube(r0: float, r1: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = 1.0
	c.radial_segments = 16
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	mi.mesh = c
	mi.material_override = skin
	add_child(mi)
	mi.top_level = true
	return mi

func _finger(at: Vector3, l1: float, l2: float, r: float, thumb: bool, index: bool) -> void:
	var base := Node3D.new()
	base.position = at
	wrist.add_child(base)
	var seg1 := _capsule(r, l1)
	seg1.position = Vector3(0, 0, -l1 * 0.5)
	base.add_child(seg1)
	var mid := Node3D.new()
	mid.position = Vector3(0, 0, -l1)
	base.add_child(mid)
	var seg2 := _capsule(r * 0.92, l2)
	seg2.position = Vector3(0, 0, -l2 * 0.5)
	mid.add_child(seg2)
	fingers.append({"base": base, "mid": mid, "thumb": thumb, "index": index})

func _capsule(r: float, l: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = l + r * 2.0
	c.radial_segments = 12
	c.rings = 4
	mi.mesh = c
	mi.rotation = Vector3(-PI / 2, 0, 0)     # capsules stand on Y; fingers point along -Z
	mi.material_override = skin_light
	return mi

static func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3, th := 1.0) -> void:
	var d := b - a
	var L := d.length()
	mi.visible = L > 0.0005
	if L < 0.00005: return
	var up := d / L
	var x := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(x * th, up * L, x.cross(up) * th), a + d * 0.5)

## shoulder: where the arm starts. hand_pos and hand_basis: the palm's centre and orientation
## (palm faces -Y, fingers point -Z). body: the body's facing, used to bend the elbow outward.
func pose(shoulder: Vector3, hand_pos: Vector3, hand_basis: Basis, body: Basis, grip: float, trigger: float, dt: float) -> void:
	var k := minf(1.0, dt * 18.0)
	curl = lerpf(curl, clampf(grip, 0.0, 1.0), k)
	point_curl = lerpf(point_curl, clampf(maxf(trigger, grip * 0.6), 0.0, 1.0), k)
	var want := hand_basis.orthonormalized().get_rotation_quaternion()
	turn = turn.slerp(want, minf(1.0, dt * 30.0)) if posed else want
	posed = true
	var hb := Basis(turn)
	wrist.global_transform = Transform3D(hb.scaled(Vector3.ONE * hand_scale), hand_pos)
	for f in fingers:
		var c: float = point_curl if f.index else curl
		if f.thumb:
			(f.base as Node3D).rotation = Vector3(0.2 - c * 0.5, side * (0.75 - c * 0.6), 0.0)
			(f.mid as Node3D).rotation.x = -c * 0.9
		else:
			(f.base as Node3D).rotation.x = -0.15 - c * 1.25
			(f.mid as Node3D).rotation.x = -0.1 - c * 1.4
	if not show_arm: return
	var w: Vector3 = hand_pos + hb.z * (0.0045 * hand_scale)
	var d := w - shoulder
	var L := d.length()
	var e: Vector3
	# rubbery arms: always a gentle bend, never longer than their full length
	var up_len := minf(upper_len, L * 0.6) if rubber else upper_len
	var low_len := minf(lower_len, L * 0.6) if rubber else lower_len
	var total := up_len + low_len
	if L >= total * 0.995 or L < 0.0001:
		e = shoulder + d * (up_len / maxf(total, 0.0001))
	else:
		var dir := d / L
		var a := (L * L + up_len * up_len - low_len * low_len) / (2.0 * L)
		var h := sqrt(maxf(0.0, up_len * up_len - a * a))
		# elbows go out to the side; crawling, they lift (like a push-up) so they stay off the floor.
		# Real-length (VR) arms drop their elbows down and back like yours do.
		var down := clampf(-(body.inverse() * dir).y * 2.0, 0.0, 1.0)
		var pole: Vector3 = body * (Vector3(side, lerpf(-0.3, 0.6, down), 0.4) if rubber else Vector3(side * 0.6, -1.0, 0.5))
		pole = pole - dir * pole.dot(dir)
		pole = pole.normalized() if pole.length() > 0.0001 else body.x * side
		e = shoulder + dir * a + pole * h
	shoulder_ball.visible = show_shoulder
	shoulder_ball.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * thickness), shoulder)
	elbow_ball.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * thickness), e)
	_stretch(upper, shoulder, e, thickness)
	_stretch(lower, e, w, thickness)

## The two ends of the upper arm, then the two ends of the forearm (for tests).
func arm_ends() -> Array:
	return [upper.global_transform * Vector3(0, -0.5, 0), upper.global_transform * Vector3(0, 0.5, 0), lower.global_transform * Vector3(0, -0.5, 0), lower.global_transform * Vector3(0, 0.5, 0)]

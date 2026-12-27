## Tools are things you hold. Squeeze the trigger (F on a computer) to use the one in your hand:
## grappling reel, flashlight, parachute pack, rubber band, radio, capsule, brick blaster. The ladder
## is used by leaning it on furniture and climbing it.
extends Node

var hook := {}             # active grapple: point, collider, local, length, reeling, hand
var rope: MeshInstance3D
var band := {}             # stretched rubber band: anchor, hand
var band_line: MeshInstance3D
var lights := {}           # hand index -> SpotLight3D
var chute: MeshInstance3D
var bricks: Array = []     # [body, born]

func _ready() -> void:
	G.tools = self
	rope = _line(Color("3a2f25"))
	band_line = _line(Color("d9a441"))
	chute = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 0.06
	dome.height = 0.06
	dome.is_hemisphere = true
	chute.mesh = dome
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("ff5a5f")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	chute.material_override = m
	chute.visible = false
	add_child(chute)

func _line(c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0007
	cyl.bottom_radius = 0.0007
	cyl.height = 1.0
	cyl.radial_segments = 6
	mi.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	return mi

func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var L := d.length()
	mi.visible = L > 0.002
	if L < 0.0001: return
	var up := d / L
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(side, up, side.cross(up)).scaled(Vector3(1, L, 1)), a + d * 0.5)

## Pointing direction of a hand: the controller grip points a little down, so tilt it up.
func aim_of(h) -> Vector3:
	if G.xr_active: return -(h.aim * Basis(Vector3.RIGHT, deg_to_rad(-35.0))).z
	return G.player.look_dir()

func label_of(body) -> String:
	return String(body.get_meta("label", "")) if body else ""

# ---------------------------------------------------------------- pickup goals
func on_pickup(_p, h, body) -> void:
	match label_of(body):
		"Grappling reel": G.goal("reel"); G.toast("Grappling reel! Aim at fabric or a top edge and squeeze the trigger.", 4.0)
		"Flashlight": G.goal("flashlight"); G.toast("Flashlight. Trigger turns it on.", 2.5)
		"Parachute pack": G.goal("parachute"); G.toast("Parachute. Hold the trigger while you fall.", 3.0)
		"Rubber band": G.goal("band"); G.toast("Rubber band. Hold the trigger, pull back, let go to fling yourself.", 4.0)
		"Ladder": G.goal("ladder")
		"Radio": G.toast("Radio. Trigger turns it on so everyone hears you, wherever they are.", 3.5)
		"Capsule": G.toast("A toy capsule! Squeeze the trigger to open it.", 3.0)
		"Brick blaster": G.toast("Brick blaster. Trigger fires a brick.", 2.5)

func on_drop(p, h, body) -> void:
	match label_of(body):
		"Grappling reel": _release_hook()
		"Flashlight": _light(h, false)
		"Parachute pack": p.floating = false; chute.visible = false
		"Rubber band": band.clear(); band_line.visible = false

# ---------------------------------------------------------------- using
func use_down(p, h) -> void:
	if not h.held: return
	match label_of(h.held):
		"Grappling reel": _fire_hook(p, h)
		"Flashlight": _light(h, not lights.has(h.i) or not lights[h.i].visible)
		"Parachute pack": p.floating = true; chute.visible = true
		"Rubber band": band = {"anchor": h.pos, "hand": h.i}
		"Radio":
			if G.net: G.net.radio = not G.net.radio
			G.toast("Radio on: everyone can hear you." if G.net and G.net.radio else "Radio off.", 2.0)
		"Capsule":
			if G.capsules: G.capsules.open(p, h)
		"Brick blaster": _fire_brick(p, h)

func use_up(p, h) -> void:
	if not h.held: return
	match label_of(h.held):
		"Grappling reel":
			if hook.get("hand", -1) == h.i: hook.reeling = false
		"Parachute pack": p.floating = false; chute.visible = false
		"Rubber band": _launch_band(p, h)

# ---------------------------------------------------------------- grappling reel
func _fire_hook(p, h) -> void:
	var from: Vector3 = h.pos
	var dir := aim_of(h)
	var hit := G.ray(from, from + dir * G.GRAPPLE_RANGE, G.ALL_MASK)
	G.sfx("zip", from, -6.0)
	if hit.is_empty():
		G.toast("Too far. The reel reaches about three metres.", 1.5)
		return
	var c = hit.collider
	if G.doors and G.doors.key_of(c) != "":
		G.doors.yank(c)
		return
	if c is RigidBody3D and c.is_in_group("fm_pickup") and G.map.can_grab(c):
		G.map.knock(c, (p.pos - hit.position).normalized() * (c as RigidBody3D).mass * 2.0, hit.position)
		return
	if hit.normal.y > 0.8 and hit.position.y < 0.03:
		G.toast("The hook slides off the floor. Aim at fabric or a top edge.", 2.0)
		return
	hook = {"point": hit.position, "collider": c, "local": (c as Node3D).global_transform.affine_inverse() * hit.position if c is Node3D else hit.position,
		"length": p.pos.distance_to(hit.position), "reeling": true, "hand": h.i}
	for hh in p.hands: hh.planted = false
	p.was_planted = false
	G.goal("grapple")

func _release_hook() -> void:
	hook.clear()
	rope.visible = false

## Called by the player while airborne: the rope keeps you within its length, and reeling shortens it.
func constrain(p, dt: float) -> void:
	if hook.is_empty(): return
	if not p.hands[hook.hand].held or label_of(p.hands[hook.hand].held) != "Grappling reel":
		_release_hook()
		return
	if is_instance_valid(hook.collider) and hook.collider is Node3D:
		hook.point = (hook.collider as Node3D).global_transform * hook.local
	if hook.reeling: hook.length = maxf(0.03, hook.length - G.REEL_SPEED * dt)
	var d: Vector3 = p.pos - hook.point
	var L := d.length()
	if L > hook.length and L > 0.0001:
		var n := d / L
		var out: float = p.vel.dot(n)
		if out > 0.0: p.vel -= n * out
		p.vel -= n * minf(0.6, (L - hook.length) * 20.0)
	if not hook.reeling and p.grounded and L < hook.length: _release_hook()

func _process(_dt: float) -> void:
	if G.player == null: return
	if not hook.is_empty(): _stretch(rope, G.player.hands[hook.hand].pos, hook.point)
	else: rope.visible = false
	if not band.is_empty(): _stretch(band_line, band.anchor, G.player.hands[band.hand].pos)
	else: band_line.visible = false
	if chute.visible: chute.global_position = G.player.pos + Vector3.UP * 0.035
	for i in lights:
		var h = G.player.hands[i]
		if lights[i].visible:
			lights[i].global_transform = Transform3D(Basis.looking_at(aim_of(h)), h.pos)
	var now := G.time
	for b in bricks.duplicate():
		if not is_instance_valid(b[0]): bricks.erase(b); continue
		if G.town and G.town.robber_hit((b[0] as Node3D).global_position): b[0].queue_free(); bricks.erase(b); continue
		if now - b[1] > 5.0: b[0].queue_free(); bricks.erase(b)

# ---------------------------------------------------------------- flashlight
func _light(h, on: bool) -> void:
	if not lights.has(h.i):
		var l := SpotLight3D.new()
		l.spot_range = 3.0
		l.spot_angle = 24.0
		l.light_energy = 2.2
		l.light_color = Color("fff1c9")
		l.shadow_enabled = false
		add_child(l)
		lights[h.i] = l
	lights[h.i].visible = on
	G.sfx("click", h.pos, -8.0)

# ---------------------------------------------------------------- rubber band
func _launch_band(p, h) -> void:
	if band.is_empty(): return
	var pull: Vector3 = band.anchor - h.pos
	band.clear()
	band_line.visible = false
	if pull.length() < 0.01: return
	for hh in p.hands: hh.planted = false
	p.was_planted = false
	p.history.clear()
	p.vel = (pull * 28.0).limit_length(2.6) + Vector3.UP * 0.3
	G.sfx("boing", p.pos, -4.0, 1.3)
	G.goal("band_fling")

# ---------------------------------------------------------------- brick blaster
func _fire_brick(p, h) -> void:
	var b := RigidBody3D.new()
	b.mass = 0.003
	b.gravity_scale = 0.45
	b.continuous_cd = true
	b.collision_layer = G.L_LOOSE
	b.collision_mask = G.ALL_MASK
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.008, 0.0048, 0.004)
	cs.shape = box
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = [Color("e3242b"), Color("ffcd03"), Color("0055bf"), Color("237841")][randi() % 4]
	mi.material_override = m
	b.add_child(mi)
	G.game.add_child(b)
	var dir := aim_of(h)
	b.global_position = h.pos + dir * 0.012
	b.linear_velocity = dir * 2.6 + p.vel
	bricks.append([b, G.time])
	G.sfx("pop", h.pos, -4.0, 0.8)

# ---------------------------------------------------------------- items the townspeople hand out
func _register(body: RigidBody3D, label: String, id: String, size: Vector3, at: Vector3) -> void:
	body.name = id + " " + label
	body.set_meta("label", label)
	body.set_meta("id", id)
	body.set_meta("kind", "tool")
	body.set_meta("grabbable", true)
	body.set_meta("dimensions", size)
	body.collision_layer = G.L_LOOSE
	body.collision_mask = G.ALL_MASK
	body.continuous_cd = true
	body.linear_damp = 0.3
	body.angular_damp = 0.9
	G.map.add_child(body)
	body.global_position = at
	body.add_to_group("fm_pickup")
	G.map.items[id] = body
	G.map.origins[body] = body.transform

func _part(parent: Node3D, size: Vector3, at: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	mi.material_override = m
	parent.add_child(mi)

func spawn_ladder(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = 0.02
	var size := Vector3(0.03, 0.22, 0.004)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	var wood := Color("c8955a")
	_part(body, Vector3(0.003, size.y, 0.003), Vector3(-0.0135, 0, 0), wood)
	_part(body, Vector3(0.003, size.y, 0.003), Vector3(0.0135, 0, 0), wood)
	for i in 10:
		_part(body, Vector3(0.027, 0.0022, 0.0022), Vector3(0, -0.1 + i * 0.022, 0), wood.lightened(0.1))
	_register(body, "Ladder", "LADDER", size, at + Vector3(0, size.y * 0.5 + 0.002, 0))
	body.rotation.z = PI / 2 * 0.98     # lying down until someone stands it up
	G.toast("The builder lent you a ladder. Grab it and lean it on furniture.", 3.5)
	return body

func spawn_blaster(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = 0.01
	var size := Vector3(0.012, 0.012, 0.03)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	_part(body, Vector3(0.012, 0.009, 0.02), Vector3(0, 0.001, 0.004), Color("ffcd03"))
	_part(body, Vector3(0.005, 0.005, 0.014), Vector3(0, 0.003, -0.012), Color("e3242b"))
	_part(body, Vector3(0.005, 0.009, 0.005), Vector3(0, -0.006, 0.008), Color("0055bf"))
	_register(body, "Brick blaster", "BLASTER", size, at + Vector3(0, 0.01, 0))
	return body

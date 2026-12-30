## The giant kid. Every so often you hear footsteps; the kid walks from the kitchen to whatever room
## you're in, opens the door, and looks around. Move while the kid can see you and you're caught and
## dropped in the rescue jar. Hide behind things, or play dead.
extends Node3D

const HOME := Vector3(9.4, 0.0, -1.6)
const SPEED := 0.85
const ROOM_PLAN := {
	"Snap City bedroom": ["Brick town", Vector3(2.17, 0, -5.35), Vector3(2.17, 0, -6.7)],
	"North Line bedroom": ["Railway", Vector3(6.47, 0, -5.35), Vector3(6.47, 0, -6.7)],
	"Dino Valley bedroom": ["Jurassic", Vector3(10.77, 0, -5.35), Vector3(10.77, 0, -6.7)],
	"bathroom": ["Bathroom", Vector3(11.39, 0, -4.6), Vector3(11.4, 0, -2.4)],
}

var phase := "away"          # away, steps, walk, open_door, look, leave
var timer := 45.0
var path: Array[Vector3] = []
var at := HOME
var yaw := 0.0
var head_yaw := 0.0
var walk := 0.0
var notice := 0.0
var room := ""
var door := ""
var door_was_shut := false
var look_point := Vector3.ZERO
var step_sound := 0.0
var reach := 0.0
var remote := false          # in co-op, a client copies the host's kid
# body parts
var hips: Array[Node3D] = []
var shoulders: Array[Node3D] = []
var neck: Node3D
var colliders: Array = []    # [node to follow, AnimatableBody3D]
var label: Label3D

func _ready() -> void:
	G.kid = self
	name = "Kid"
	_build()
	global_position = HOME
	visible = false
	_set_solid(false)

## An invisible box that pushes you around, following a part of the kid.
func _solid(parent: Node3D, size: Vector3, at_: Vector3) -> void:
	var marker := Node3D.new()
	marker.position = at_
	parent.add_child(marker)
	var body := AnimatableBody3D.new()
	body.name = "Kid collider"
	body.collision_layer = G.L_FURNITURE
	body.collision_mask = G.L_LOOSE
	body.sync_to_physics = true
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	G.game.add_child.call_deferred(body)
	colliders.append([marker, body])

func _build() -> void:
	var skin := Shapes.mat(Color("eab48e"), 0.65, 0.2)
	var jeans := Shapes.mat(Color("3d5f93"), 0.9)
	var denim_dark := Shapes.mat(Color("2c476f"), 0.9)
	var shirt := Shapes.mat(Color("e4572e"), 0.85)
	var stripe := Shapes.mat(Color("ffd166"), 0.85)
	var shoe := Shapes.mat(Color("f4f4f4"), 0.6)
	var sole := Shapes.mat(Color("5a6270"), 0.7)
	var lace := Shapes.mat(Color("2fa3d6"), 0.6)
	var sock := Shapes.mat(Color("ffffff"), 0.9)
	var hair := Shapes.mat(Color("4a2f1e"), 0.7, 0.15)
	var belt := Shapes.mat(Color("5b3a22"), 0.6)
	var dark := Shapes.mat(Color("1d1d1d"), 0.4)
	var white := Shapes.mat(Color("ffffff"), 0.3)
	var lips := Shapes.mat(Color("b5654f"), 0.6)
	# legs: tapered jeans with rolled cuffs, socks and chunky trainers
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(0.075 * side, 0.62, 0)
		add_child(hip)
		Shapes.sphere(hip, 0.063, jeans, Vector3.ZERO)
		Shapes.cylinder(hip, 0.05, 0.063, 0.5, jeans, Vector3(0, -0.25, 0))
		Shapes.sphere(hip, 0.055, jeans, Vector3(0, -0.27, -0.004), Vector3(1, 0.7, 1))     # knee
		Shapes.cylinder(hip, 0.056, 0.056, 0.045, denim_dark, Vector3(0, -0.5, 0))
		Shapes.cylinder(hip, 0.043, 0.043, 0.04, sock, Vector3(0, -0.54, 0))
		Shapes.capsule(hip, 0.052, 0.25, shoe, Vector3(0, -0.583, -0.04), Vector3(PI / 2, 0, 0), Vector3(1.12, 1, 0.7))
		Shapes.box(hip, Vector3(0.112, 0.022, 0.25), sole, Vector3(0, -0.612, -0.04))
		for k in 3: Shapes.box(hip, Vector3(0.068, 0.008, 0.012), lace, Vector3(0, -0.5445 - k * 0.0008, -0.062 - k * 0.026))
		_solid(hip, Vector3(0.11, 0.6, 0.12), Vector3(0, -0.3, 0))
		_solid(hip, Vector3(0.12, 0.07, 0.24), Vector3(0, -0.6, -0.04))
		hips.append(hip)
	# hips, belt and a striped T-shirt
	Shapes.cylinder(self, 0.15, 0.155, 0.14, jeans, Vector3(0, 0.64, 0), Vector3.ZERO, Vector3(1, 1, 0.68))
	Shapes.cylinder(self, 0.158, 0.158, 0.03, belt, Vector3(0, 0.695, 0), Vector3.ZERO, Vector3(1, 1, 0.69))
	Shapes.box(self, Vector3(0.04, 0.03, 0.01), Shapes.mat(Color("d9b44a"), 0.3), Vector3(0, 0.695, -0.108))
	Shapes.capsule(self, 0.16, 0.5, shirt, Vector3(0, 0.87, 0), Vector3.ZERO, Vector3(1, 1, 0.64))
	for y in [0.8, 0.9]: Shapes.cylinder(self, 0.162, 0.162, 0.045, stripe, Vector3(0, y, 0), Vector3.ZERO, Vector3(1, 1, 0.645), 24)
	Shapes.torus(self, 0.042, 0.07, shirt, Vector3(0, 1.095, 0), Vector3.ZERO, Vector3(1, 1.4, 0.85))
	_solid(self, Vector3(0.32, 0.44, 0.18), Vector3(0, 0.84, 0))
	# arms: short sleeves, skin arms and mitten hands with thumbs
	for side in [-1.0, 1.0]:
		var sh := Node3D.new()
		sh.position = Vector3(0.2 * side, 1.02, 0)
		add_child(sh)
		Shapes.sphere(sh, 0.06, shirt, Vector3.ZERO)
		Shapes.cylinder(sh, 0.052, 0.058, 0.15, shirt, Vector3(0, -0.07, 0))
		Shapes.capsule(sh, 0.041, 0.36, skin, Vector3(0, -0.27, 0))
		Shapes.sphere(sh, 0.046, skin, Vector3(0, -0.475, -0.005), Vector3(0.78, 1.1, 0.6))
		Shapes.capsule(sh, 0.015, 0.06, skin, Vector3(-0.025 * side, -0.46, -0.025), Vector3(0.5, 0, 0.6 * side))
		shoulders.append(sh)
	# head: round face, ears, eyes that look where the kid looks, brows, nose and a mop of hair
	neck = Node3D.new()
	neck.position = Vector3(0, 1.08, 0)
	add_child(neck)
	Shapes.cylinder(neck, 0.046, 0.044, 0.07, skin, Vector3(0, 0.0, 0))
	Shapes.sphere(neck, 0.125, skin, Vector3(0, 0.145, 0), Vector3(1, 1.08, 1), 24)
	for side in [-1.0, 1.0]:
		Shapes.sphere(neck, 0.03, skin, Vector3(0.124 * side, 0.135, 0.005), Vector3(0.5, 1, 0.8))
		Shapes.sphere(neck, 0.024, white, Vector3(0.046 * side, 0.15, -0.111), Vector3(1, 1.15, 0.5))
		Shapes.sphere(neck, 0.0125, dark, Vector3(0.046 * side, 0.149, -0.121), Vector3(1, 1.1, 0.6))
		Shapes.sphere(neck, 0.004, white, Vector3(0.05 * side, 0.155, -0.127))
		Shapes.box(neck, Vector3(0.045, 0.009, 0.012), hair, Vector3(0.047 * side, 0.188, -0.115), Vector3(0, 0, -0.12 * side))
		Shapes.sphere(neck, 0.02, Shapes.mat(Color("f0a08a"), 0.8), Vector3(0.075 * side, 0.1, -0.092), Vector3(1, 0.7, 0.4))
	Shapes.sphere(neck, 0.019, skin, Vector3(0, 0.118, -0.128), Vector3(1, 0.9, 1))
	Shapes.capsule(neck, 0.007, 0.05, lips, Vector3(0, 0.077, -0.116), Vector3(0, 0, PI / 2))
	Shapes.sphere(neck, 0.133, hair, Vector3(0, 0.19, 0.02), Vector3(1.0, 0.82, 1.02), 24)
	for t in [[-0.055, 0.24, -0.085, 0.045], [0.0, 0.25, -0.095, 0.05], [0.055, 0.24, -0.085, 0.043], [0.09, 0.205, -0.07, 0.038], [-0.09, 0.205, -0.07, 0.036]]:
		Shapes.sphere(neck, t[3], hair, Vector3(t[0], t[1], t[2]), Vector3(1, 0.75, 1))
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0009
	label.font_size = 48
	label.outline_size = 12
	label.position = Vector3(0, 1.5, 0)
	label.modulate = Color("ffd166")
	label.visible = false
	add_child(label)

func _set_solid(on: bool) -> void:
	for c in colliders:
		var b: AnimatableBody3D = c[1]
		b.collision_layer = G.L_FURNITURE if on else 0

func jar_point() -> Vector3:
	for body in G.map.items.values():
		if String(body.get_meta("label", "")) == "Rescue jar": return (body as Node3D).global_position + Vector3(0, 0.035, 0)
	return Vector3(0.796, 0.9, -6.226)

# ---------------------------------------------------------------- the visit
func _plan(target_room: String) -> void:
	room = target_room
	path.clear()
	door = ""
	path.append(Vector3(7.5, 0, -3.5))
	path.append(Vector3(7.5, 0, -5.0))
	if ROOM_PLAN.has(room):
		var plan: Array = ROOM_PLAN[room]
		door = plan[0]
		var dp: Vector3 = plan[1]
		path.append(Vector3(dp.x, 0, -5.0))
		path.append(dp)
		look_point = plan[2]
	elif room == "living room":
		path.append(Vector3(4.55, 0, -5.0))
		path.append(Vector3(4.55, 0, -3.5))
		look_point = Vector3(3.2, 0, -2.3)
	elif room == "kitchen":
		path.clear()
		path.append(Vector3(8.4, 0, -2.4))
		look_point = Vector3(7.4, 0, -2.4)
	else:
		var x := clampf(G.player.pos.x, 0.6, 12.3)
		path.append(Vector3(x, 0, -5.0))
		look_point = Vector3(x, 0, -5.0)

func _physics_process(dt: float) -> void:
	if not G.player or not G.game.started: return
	if remote:
		_animate(dt)
		_update_colliders()
		_detect(dt)
		return
	timer -= dt
	match phase:
		"away":
			if timer <= 0.0 and G.player.state == "play":
				var r := G.room_of(G.player.pos)
				if r == "porch" or r == "outside":
					timer = 10.0
				else:
					_plan(r)
					phase = "steps"
					timer = 4.0
					G.toast("Footsteps! The kid is coming. Hide or play dead!", 4.0)
		"steps":
			_footsteps(dt, true)
			if timer <= 0.0:
				phase = "walk"
				visible = true
				_set_solid(true)
				at = HOME
		"walk":
			if _walk_path(dt):
				if door != "" and G.doors and not G.doors.is_open(door):
					phase = "open_door"
					timer = 0.9
					door_was_shut = true
					G.doors.set_open(door, true)
					reach = 1.0
				else:
					if door != "": door_was_shut = false
					path.clear()
					path.append(look_point)
					phase = "enter"
		"open_door":
			if timer <= 0.0:
				reach = 0.0
				path.clear()
				path.append(look_point)
				phase = "enter"
		"enter":
			if _walk_path(dt):
				phase = "look"
				timer = randf_range(5.0, 7.5)
				label.text = "Hmm…"
				label.visible = true
		"look":
			head_yaw = sin((7.0 - timer) * 1.1) * 0.9
			if timer <= 0.0:
				label.visible = false
				head_yaw = 0.0
				path.clear()
				if ROOM_PLAN.has(room): path.append(ROOM_PLAN[room][1])
				path.append(Vector3(7.5, 0, -5.0))
				path.append(Vector3(7.5, 0, -3.5))
				path.append(HOME)
				phase = "leave"
		"leave":
			if door != "" and door_was_shut and room != "" and ROOM_PLAN.has(room) and at.distance_to(ROOM_PLAN[room][1]) < 0.15:
				G.doors.set_open(door, false)
				door_was_shut = false
			if _walk_path(dt):
				phase = "away"
				visible = false
				_set_solid(false)
				timer = randf_range(40.0, 70.0)
				notice = 0.0
	_animate(dt)
	_update_colliders()
	if phase in ["enter", "look", "leave", "open_door"]: _detect(dt)
	if G.net: G.net.kid_state(self)

func _walk_path(dt: float) -> bool:
	if path.is_empty(): return true
	var target: Vector3 = path[0]
	var d := target - at
	d.y = 0.0
	var step := SPEED * dt
	if d.length() <= step:
		at = target
		path.pop_front()
		return path.is_empty()
	at += d.normalized() * step
	yaw = lerp_angle(yaw, atan2(-d.x, -d.z), minf(1.0, dt * 6.0))
	walk += dt * 6.5
	_footsteps(dt, false)
	return false

func _footsteps(dt: float, distant: bool) -> void:
	step_sound -= dt
	if step_sound <= 0.0:
		step_sound = 0.55
		var where := at if not distant else HOME
		G.sfx("thump", where if not distant else G.player.pos + Vector3(0.6, 0.2, 0.6), 4.0 if not distant else -6.0, randf_range(0.85, 1.05))

func _animate(dt: float) -> void:
	global_position = at
	rotation.y = yaw
	var moving := phase in ["walk", "enter", "leave"]
	var swing := sin(walk) * 0.45 if moving else 0.0
	hips[0].rotation.x = swing
	hips[1].rotation.x = -swing
	shoulders[0].rotation.x = -swing * 0.8
	shoulders[1].rotation.x = swing * 0.8 - reach * 1.4
	neck.rotation.y = head_yaw
	neck.rotation.x = -0.45 if phase == "look" else -0.2

func _update_colliders() -> void:
	for c in colliders:
		var b: AnimatableBody3D = c[1]
		if b.is_inside_tree(): b.global_transform = (c[0] as Node3D).global_transform

# ---------------------------------------------------------------- spotting you
func eye() -> Vector3:
	return neck.global_position + Vector3(0, 0.15, 0)

func _detect(dt: float) -> void:
	var p = G.player
	if not visible or p.state != "play" or p.playing_dead:
		notice = maxf(0.0, notice - dt * 0.5)
		return
	var e := eye()
	var to: Vector3 = p.pos - e
	var dist := to.length()
	var view := -neck.global_basis.z
	view.y = 0.0
	var flat := Vector3(to.x, 0, to.z)
	var seen := dist < 4.2 and flat.length() > 0.001 and view.normalized().dot(flat.normalized()) > cos(deg_to_rad(60.0))
	if seen:
		var hit := G.ray(e, p.pos, G.WORLD_MASK)
		if not hit.is_empty() and hit.position.distance_to(p.pos) > G.BODY_R * 2.0: seen = false
	if seen and p.is_moving():
		notice += dt * (2.2 if dist < 1.6 else 1.2)
		label.text = "!" if notice > 0.5 else "?"
		label.visible = true
	else:
		notice = maxf(0.0, notice - dt * 0.4)
	if notice >= 1.0:
		notice = 0.0
		reach = 1.0
		label.text = "Gotcha!"
		p.catch_in(jar_point())
		G.sfx("boing", p.pos, 0.0, 0.6)
		if G.net: G.net.event("caught")

## Co-op: the host's kid, copied here.
func apply_net(d: Dictionary) -> void:
	remote = true
	at = Vector3(d.x, 0, d.z)
	yaw = d.yaw
	head_yaw = d.head
	walk = d.walk
	reach = d.reach
	phase = d.phase
	visible = d.visible
	_set_solid(visible)
	room = d.room

## You: a finger monster's head-body ball and two hands. Gorilla Tag movement: a hand that touches
## something stays put, and moving the controller then moves you instead. Let go while moving to fling.
## The same code runs from Quest controllers, tracked hands, or the mouse and keyboard on a computer.
extends Node3D

class HandState:
	var i := 0
	var pos := Vector3.ZERO          # where the hand is drawn
	var target := Vector3.ZERO       # where the controller (or mouse) wants it
	var last_target := Vector3.ZERO
	var planted := false
	var point := Vector3.ZERO        # contact point while planted
	var normal := Vector3.UP
	var collider: Object = null
	var col_local := Vector3.ZERO    # the contact in the collider's own space, so doors, the train and Lou carry it
	var slide := 0.0                 # 0 grippy, near 1 slippery
	var grip := 0.0
	var trigger := 0.0
	var grip_on := false
	var trigger_on := false
	var held: RigidBody3D = null
	var socket: Node3D
	var vel := Vector3.ZERO
	var aim := Basis()
	var visual: MonsterHand

const SHOULDER := [Vector3(-0.013, -0.01, -0.004), Vector3(0.013, -0.01, -0.004)]
const REST := [Vector3(-0.024, -0.02, -0.032), Vector3(0.024, -0.02, -0.032)]

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var hands: Array[HandState] = []
var history: Array[Vector3] = []
var was_planted := false
var grounded := false
var ground_vel := Vector3.ZERO
var ground_collider: Object = null
var yaw := 0.0
var pitch := -0.15
var state := "play"               # play, caught, menu, won
var playing_dead := false
var floating := false             # parachute open
var third_person := false
var air_time := 0.0
var bounce_cooldown := 0.0
var no_grip := 0.0               # a moment after hopping when hands can't grip
var body_visual: Node3D

# XR
var rig: XROrigin3D
var xr_camera: XRCamera3D
var controllers: Array[XRController3D] = []
var last_cam_local := Vector3.ZERO
var snap_ready := true
# desktop
var camera: Camera3D
var drag := [Vector3.ZERO, Vector3.ZERO]
var dragging := [false, false]
var crawl_phase := 0.0
var crawl_dir := 0.0

func _ready() -> void:
	G.player = self
	for i in 2:
		var h := HandState.new()
		h.i = i
		h.socket = Node3D.new()
		h.socket.name = "Hand socket %d" % i
		add_child(h.socket)
		h.socket.top_level = true
		hands.append(h)
	_build_visuals()
	if G.xr_active: _build_rig()
	else:
		camera = Camera3D.new()
		camera.near = 0.002
		camera.far = 60.0
		camera.fov = 78.0
		camera.top_level = true
		add_child(camera)
		camera.current = true
	respawn_at(_spawn_point())

func _spawn_point() -> Transform3D:
	var key := "Spawn_0%d" % G.SPAWN_OF.get(G.color, 1)
	if G.map and G.map.spawns.has(key):
		var n: Node3D = G.map.spawns[key]
		return Transform3D(Basis(), n.global_position + Vector3(0, G.BODY_R + 0.003, 0.03))
	return Transform3D(Basis(), Vector3(1.75, 0.03, -7.35))

func respawn_at(t: Transform3D) -> void:
	pos = t.origin
	vel = Vector3.ZERO
	history.clear()
	yaw = PI    # face the town
	pitch = -0.15
	for h in hands:
		h.planted = false
		if h.held: drop(h)
		h.pos = pos
		h.target = pos
	state = "play"
	playing_dead = false
	_place_view()

func respawn() -> void:
	respawn_at(_spawn_point())
	G.toast("Back with your team", 2.0)

# ---------------------------------------------------------------- visuals
func rubber(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.35
	m.rim_enabled = true
	m.rim = 0.4
	return m

func _build_visuals() -> void:
	var c: Color = G.MONSTERS[G.color][0]
	for h in hands:
		h.visual = MonsterHand.new()
		h.visual.name = "Left hand" if h.i == 0 else "Right hand"
		add_child(h.visual)
		h.visual.setup(h.i == 0, c, true)

func set_color(k: String) -> void:
	var c: Color = G.MONSTERS[k][0]
	for h in hands: h.visual.set_color(c)
	if body_visual: body_visual.queue_free(); body_visual = null

## How a hand model sits on a controller's grip pose. OpenXR's grip pose runs its -Z axis along the
## handle (little finger to thumb) and its X axis through the palm, so an open hand's fingers point
## along -Y and the palms face each other.
const GRIP_TO_HAND := [Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)), Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))]

func _draw_arms() -> void:
	var look := _look_basis()
	var body := _yaw_basis()
	var dt := get_physics_process_delta_time()
	for h in hands:
		var shoulder: Vector3 = pos + look * SHOULDER[h.i]
		var hb: Basis
		var at := h.pos
		var grip := h.grip
		var trig := h.trigger
		if G.xr_active:
			# your real arms, shrunk to the game's scale: shoulders just below and behind your eyes,
			# about 0.65 m of arm, slimmer so they don't fill the view when you look down
			shoulder = pos + body * Vector3(0.011 if h.i == 1 else -0.011, -0.012, 0.004)
			h.visual.upper_len = 0.0165
			h.visual.lower_len = 0.0165
			h.visual.hand_scale = 0.8
			h.visual.thickness = 0.7
			h.visual.rubber = false
			h.visual.show_shoulder = false
		else:
			h.visual.upper_len = 0.042
			h.visual.lower_len = 0.04
			h.visual.hand_scale = 1.0
			h.visual.thickness = 1.0
			h.visual.rubber = true
			h.visual.show_shoulder = true
		if h.planted:
			# palm flat on what it's holding: fingers up on walls, pointing where you look on floors and tables
			var n := h.normal
			var f: Vector3
			if absf(n.y) < 0.6: f = Vector3.UP - n * n.y
			else: f = -look.z - n * (-look.z).dot(n)
			if f.length() < 0.001: f = n.cross(body.x)
			f = f.normalized()
			hb = Basis(n.cross(-f), n, -f)
			at = h.point - n * (G.HAND_R - MonsterHand.PALM.y * h.visual.hand_scale)
			grip = maxf(grip, 0.25)
		elif G.xr_active:
			hb = h.aim * GRIP_TO_HAND[h.i]
		else:
			hb = look
			grip = 1.0 if h.held else 0.15
		h.visual.pose(shoulder, at, hb, body, grip, trig, dt)
		h.socket.global_transform = Transform3D(h.aim, h.pos)

# ---------------------------------------------------------------- XR rig
func _build_rig() -> void:
	rig = XROrigin3D.new()
	rig.name = "XR rig"
	rig.world_scale = G.XR_SCALE
	G.game.add_child.call_deferred(rig)
	xr_camera = XRCamera3D.new()
	xr_camera.near = 0.002
	xr_camera.far = 60.0
	rig.add_child(xr_camera)
	for side in ["left_hand", "right_hand"]:
		var c := XRController3D.new()
		c.tracker = side
		c.pose = "grip"
		c.name = side
		rig.add_child(c)
		controllers.append(c)

func _look_basis() -> Basis:
	if G.xr_active and xr_camera and xr_camera.is_inside_tree(): return xr_camera.global_basis.orthonormalized()
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))

func _yaw_basis() -> Basis:
	if G.xr_active and xr_camera and xr_camera.is_inside_tree():
		var f := -xr_camera.global_basis.z
		return Basis(Vector3.UP, atan2(-f.x, -f.z))
	return Basis(Vector3.UP, yaw)

func look_dir() -> Vector3:
	return -_look_basis().z

func eye() -> Vector3:
	return pos

# ---------------------------------------------------------------- input
func _unhandled_input(e: InputEvent) -> void:
	if G.xr_active or state == "menu": return
	if e is InputEventMouseButton:
		if e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and G.ui and not G.ui.menu_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if e.button_index == MOUSE_BUTTON_LEFT: dragging[0] = e.pressed
		elif e.button_index == MOUSE_BUTTON_RIGHT: dragging[1] = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			for i in 2:
				if dragging[i]: drag[i] += _look_basis() * Vector3(0, 0, -0.004)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			for i in 2:
				if dragging[i]: drag[i] += _look_basis() * Vector3(0, 0, 0.004)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if dragging[0] or dragging[1]:
			var d: Vector3 = _look_basis() * Vector3(e.relative.x, -e.relative.y, 0.0) * 0.00025
			for i in 2:
				if dragging[i]: drag[i] = (drag[i] + d).limit_length(G.ARM_MAX * 0.9)
		else:
			yaw -= e.relative.x * 0.0025
			pitch = clampf(pitch - e.relative.y * 0.0025, -1.45, 1.45)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.is_action("hop"): hop()
		elif e.is_action("use_tool"): _use(hands[1], true)
		elif e.is_action("grab"): _desktop_grab()
		elif e.is_action("play_dead"): toggle_dead()
		elif e.is_action("camera_toggle"): third_person = not third_person
		elif e.is_action("respawn") and state == "caught": respawn()
	elif e is InputEventKey and not e.pressed and e.is_action("use_tool"):
		_use(hands[1], false)

func _read_desktop(dt: float) -> void:
	var fwd := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	yaw += (Input.get_action_strength("turn_left") - Input.get_action_strength("turn_right")) * 2.2 * dt
	crawl_dir = lerpf(crawl_dir, fwd, minf(1.0, dt * 8.0))
	var look := _look_basis()
	var flat := _yaw_basis()
	if absf(fwd) > 0.1: crawl_phase += dt * 2.4
	for i in 2:
		if not dragging[i]: drag[i] = drag[i].lerp(Vector3.ZERO, minf(1.0, dt * 6.0))
		var off: Vector3 = look * REST[i] + drag[i]
		if absf(crawl_dir) > 0.1:
			# a crawling stroke: reach forward low, pull back along the floor, lift and return
			var ph := fmod(crawl_phase + i * 0.5, 1.0)
			var reach := -0.055 * signf(crawl_dir)
			var z := lerpf(reach, -reach * 0.25, ph / 0.6) if ph < 0.6 else lerpf(-reach * 0.25, reach, (ph - 0.6) / 0.4)
			var y := -0.04 if ph < 0.6 else -0.008
			off = off.lerp(flat * Vector3(REST[i].x * 0.9, y, z), clampf(absf(crawl_dir), 0.0, 1.0))
		hands[i].target = pos + off.limit_length(G.ARM_MAX * 0.95)
		hands[i].aim = look

func _read_xr(dt: float) -> void:
	if not rig or not rig.is_inside_tree(): return
	var cam_local := xr_camera.transform.origin
	var delta := rig.global_basis * (cam_local - last_cam_local)
	last_cam_local = cam_local
	if state == "play" and delta.length() < 0.05:
		pos = move_body(pos, pos + delta, false)
	_place_view()
	for i in 2:
		var c := controllers[i]
		var h := hands[i]
		h.target = c.global_position
		h.aim = c.global_basis.orthonormalized()
		h.grip = c.get_float("grip")
		h.trigger = c.get_float("trigger")
	# right stick: snap turn (or smooth turn in settings); left stick: nothing, movement is by hand
	var stick := controllers[1].get_vector2("primary")
	if G.setting("smooth_turn", false):
		_turn(-stick.x * 2.0 * dt)
	elif absf(stick.x) > 0.7 and snap_ready:
		_turn(-signf(stick.x) * deg_to_rad(30.0))
		snap_ready = false
	elif absf(stick.x) < 0.3: snap_ready = true
	# buttons
	var by := controllers[1].is_button_pressed("by_button") or controllers[0].is_button_pressed("by_button")
	if by and not _by_was: toggle_dead()
	_by_was = by
	var ax := controllers[1].is_button_pressed("ax_button")
	if ax and not _ax_was:
		if state == "caught": respawn()
		else: hop()
	_ax_was = ax
	var menu_btn := controllers[0].is_button_pressed("menu_button")
	if menu_btn and not _menu_was and G.ui: G.ui.toggle_menu()
	_menu_was = menu_btn
	if G.net: G.net.set_talking(controllers[0].get_float("trigger") > 0.6 and not hands[0].held)

var _by_was := false
var _ax_was := false
var _menu_was := false

func _turn(a: float) -> void:
	if not rig: return
	var pivot := xr_camera.global_position
	var t := rig.global_transform
	t.origin -= pivot
	t = Transform3D(Basis(Vector3.UP, a), Vector3.ZERO) * t
	t.origin += pivot
	rig.global_transform = t

func _place_view() -> void:
	if G.xr_active and rig and rig.is_inside_tree():
		rig.global_position = pos - rig.global_basis * xr_camera.transform.origin
	elif camera:
		var b := _look_basis()
		if third_person:
			var want := pos - b.z * 0.11 + Vector3.UP * 0.035
			var hit := G.ray(pos, want)
			camera.global_transform = Transform3D(b, hit.position + (pos - hit.position).normalized() * 0.004 if hit else want)
		else:
			camera.global_transform = Transform3D(b, pos + Vector3.UP * 0.004)
	global_position = pos

# ---------------------------------------------------------------- the physics step
func _physics_process(dt: float) -> void:
	if not G.map or not G.map.loaded: return
	bounce_cooldown = maxf(0.0, bounce_cooldown - dt)
	no_grip = maxf(0.0, no_grip - dt)
	if G.xr_active: _read_xr(dt)
	else: _read_desktop(dt)
	if state == "menu":
		# hands still follow the controllers so you can point at the menu
		for h in hands: h.pos = _reach(h.target)
		_place_view()
		_draw_arms()
		return
	if state == "caught":
		_hold_in_jar()
	elif state == "play":
		_step(dt)
	_grips_and_triggers()
	for h in hands:
		h.vel = (h.pos - h.last_target) / dt if dt > 0.0 else Vector3.ZERO
		h.last_target = h.pos
	_place_view()
	_draw_arms()
	_update_body_visual()

func _step(dt: float) -> void:
	# riding: whatever you stand on carries you
	if grounded and ground_vel.length() > 0.0001 and not was_planted:
		pos = move_body(pos, pos + ground_vel * dt, false)
	if playing_dead:
		for h in hands:
			h.planted = false
			h.pos = h.pos.lerp(pos + Vector3(0, -0.02, 0), 0.2)
		_fall(dt)
		return
	var push := Vector3.ZERO
	var n_push := 0
	for h in hands:
		if h.held:
			h.planted = false
			h.pos = _reach(h.target)
			continue
		if h.planted:
			if is_instance_valid(h.collider) and h.collider is Node3D:
				h.point = (h.collider as Node3D).global_transform * h.col_local
			var off := h.target - h.point
			var out := off.dot(h.normal)
			if out > G.HAND_R * G.tune("release") or (h.target - pos).length() > G.ARM_MAX * 1.3 or not is_instance_valid(h.collider):
				h.planted = false
			else:
				if h.slide > 0.0:
					h.point += (off - h.normal * out) * h.slide
					if is_instance_valid(h.collider) and h.collider is Node3D: h.col_local = (h.collider as Node3D).global_transform.affine_inverse() * h.point
				push += h.point - h.target
				n_push += 1
				h.pos = h.point
				if G.doors: G.doors.hand_on(h)
		# on a computer a hand only grips while you're steering it (dragging or crawling), so a resting
		# hand never pins you in place; in VR any touch grips, like Gorilla Tag
		var active: bool = (G.xr_active or dragging[h.i] or absf(crawl_dir) > 0.1) and no_grip <= 0.0
		if h.planted and not active: h.planted = false
		if not h.planted:
			# a hand left far behind (after a ride or a respawn) starts again from the body, so it can't snag on things
			if h.pos.distance_to(pos) > G.ARM_MAX * 1.5: h.pos = pos
			var to := _reach(h.target)
			var hit := _hand_ray(h, to)
			if hit.is_empty():
				h.pos = to
			elif active and _can_plant(h, hit):
				h.planted = true
				h.point = hit.point + hit.normal * G.HAND_R
				h.normal = hit.normal
				h.collider = hit.collider
				h.col_local = (h.collider as Node3D).global_transform.affine_inverse() * h.point if h.collider is Node3D else h.point
				h.slide = _slide_of(h.collider)
				h.pos = h.point
				var speed := (to - h.last_target).length() / maxf(dt, 0.001)
				if speed > 0.15: G.sfx("squeak", h.point, linear_to_db(clampf(speed / 1.5, 0.05, 1.0)), randf_range(0.9, 1.25))
				push += h.point - h.target
				n_push += 1
			else:
				h.pos = hit.point + hit.normal * G.HAND_R
	if n_push > 0:
		var move := push / n_push
		var before := pos
		pos = move_body(pos, pos + move.limit_length(0.03), true)
		history.append((pos - before) / dt)
		if history.size() > 8: history.pop_front()
		vel = Vector3.ZERO
		was_planted = true
		air_time = 0.0
	else:
		if was_planted: _launch()
		was_planted = false
		_fall(dt)

## Where a hand meets the world on its way to the target. A ray from inside your body out to the
## target (plus the hand's size) is exact, and because it starts inside you a hand can never end up
## on the far side of a floor or wall. (Physics sweeps with such a small ball sink a few millimetres
## into surfaces before they report a hit, which let hands slip through the floor.)
func _hand_ray(h: HandState, to: Vector3) -> Dictionary:
	var s: Vector3 = pos + _look_basis() * (SHOULDER[h.i] * 0.5)
	var d := to - s
	var L := d.length()
	if L < 0.0001: return {}
	var hit := G.ray(s, to + d / L * G.HAND_R, G.ALL_MASK)
	if hit.is_empty(): return {}
	var n: Vector3 = hit.normal
	if n.dot(d) > 0.0: n = -n
	return {"point": hit.position, "normal": n, "collider": hit.collider, "velocity": Vector3.ZERO}

func _reach(t: Vector3) -> Vector3:
	var d := t - pos
	return pos + d.limit_length(G.ARM_MAX)

func _launch() -> void:
	var v := Vector3.ZERO
	for h in history: v += h
	if history.size(): v /= history.size()
	history.clear()
	v *= G.tune("jump_mult")
	vel = v.limit_length(G.tune("max_jump")) if v.length() > G.tune("min_launch") else v * 0.5

func _fall(dt: float) -> void:
	air_time += dt
	vel.y -= G.tune("gravity") * dt
	if floating: vel.y = maxf(vel.y, -0.22 if not G.xr_active else -0.06)
	vel.y = maxf(vel.y, -G.tune("max_fall"))
	var drag_k := G.tune("ground_drag") if grounded else G.tune("air_drag")
	vel.x *= exp(-drag_k * dt)
	vel.z *= exp(-drag_k * dt)
	if G.tools: G.tools.constrain(self, dt)
	pos = move_body(pos, pos + vel * dt, true)
	# resting check: stay grounded on the floor without jitter
	var below := G.sweep(pos, pos + Vector3.DOWN * 0.002, G.BODY_R, G.ALL_MASK)
	grounded = not below.is_empty() and below.normal.y > 0.55
	if grounded:
		ground_vel = below.velocity
		ground_collider = below.collider
		if vel.y < 0.0: vel.y = 0.0
	else:
		ground_vel = Vector3.ZERO
		ground_collider = null

## Moves the ball from a toward b, sliding along whatever it meets.
func move_body(a: Vector3, b: Vector3, affect_velocity: bool) -> Vector3:
	var p := a
	var rem := b - a
	for it in 3:
		if rem.length() < 0.000001: break
		var hit := G.sweep(p, p + rem, G.BODY_R, G.ALL_MASK)
		if hit.is_empty():
			p += rem
			break
		p += rem * hit.fraction
		var n: Vector3 = hit.normal
		if n.y > 0.55:
			grounded = true
			ground_vel = hit.velocity
		rem *= (1.0 - hit.fraction)
		rem -= n * rem.dot(n)
		if affect_velocity:
			var into := vel.dot(n)
			if into < 0.0:
				var bouncy := _bouncy(hit.collider)
				vel -= n * into * (1.0 + (0.85 if bouncy else 0.0))
				if bouncy and bounce_cooldown <= 0.0 and -into > 0.4:
					G.sfx("boing", p, -6.0)
					bounce_cooldown = 0.2
				elif -into > 0.8: G.sfx("squeak", p, -8.0, 0.7)
		if hit.collider and hit.collider.is_in_group("fm_pickup") and affect_velocity and vel.length() > 0.5 and G.map.can_grab(hit.collider):
			G.map.knock(hit.collider, vel * 0.002, hit.point)
		p += n * 0.0001
	# moving things (Lou, doors, the train) can push into you
	for it in 4:
		var o := G.overlap(p, G.BODY_R, G.ALL_MASK)
		if o.is_empty() or o.depth <= 0.00005: break
		p += o.normal * (o.depth + 0.0001)
		if o.normal.y > 0.55: grounded = true
		if affect_velocity and vel.dot(o.normal) < 0.0: vel -= o.normal * vel.dot(o.normal)
	# safety net: something big shoving you can never push you through the floor
	if p.y < G.BODY_R - 0.008 and p.x > -1.0 and p.x < 14.0 and p.z > -11.0 and p.z < 2.0:
		p.y = G.BODY_R + 0.001
		if affect_velocity and vel.y < 0.0: vel.y = 0.0
	return p

func _can_plant(h: HandState, hit: Dictionary) -> bool:
	var c = hit.collider
	if c == null: return false
	if c is RigidBody3D and c.is_in_group("fm_pickup") and G.map.can_grab(c):
		var speed := h.vel.length()
		if speed > 0.6 and not G.map.holds.has(c):
			G.map.knock(c, h.vel.limit_length(1.5) * (c as RigidBody3D).mass * 0.4, hit.point)
			return false
		if not (c as RigidBody3D).freeze and (c as RigidBody3D).mass < 0.05: return false   # light loose things just get pushed
	return true

func _slide_of(c) -> float:
	if c == null or not (c is Node): return 0.0
	var n := String((c as Node).get_parent().name) if (c as Node).get_parent() else ""
	if n.contains("Glass") or n.contains("glazed") or n.contains("Ice") or n.contains("Mirror"): return 0.85
	return 0.0

func _bouncy(c) -> bool:
	if c == null or not (c is Node): return false
	var n := String((c as Node).name) + String((c as Node).get_parent().name if (c as Node).get_parent() else "")
	return n.contains("Pillow") or n.contains("Cushion") or n.contains("Mattress") or n.contains("Trampoline") or n.contains("ball")

func hop() -> void:
	if state != "play" or playing_dead: return
	if grounded or was_planted:
		vel = _yaw_basis() * Vector3(0, G.tune("hop"), -G.tune("hop_forward"))
		no_grip = 0.25
		for h in hands:
			h.planted = false
		was_planted = false
		grounded = false
		history.clear()
		G.sfx("squeak", pos, -10.0, 1.4)

func toggle_dead() -> void:
	if state != "play": return
	playing_dead = not playing_dead
	G.toast("Playing dead. Don't move!" if playing_dead else "Back to life", 2.0)

# ---------------------------------------------------------------- grabbing and tools
func _grips_and_triggers() -> void:
	if not G.xr_active: return
	for h in hands:
		var g_on := h.grip > 0.6
		if g_on and not h.grip_on: _grab(h)
		elif not g_on and h.grip_on and h.held: drop(h)
		h.grip_on = g_on
		var t_on := h.trigger > 0.6
		if t_on != h.trigger_on: _use(h, t_on)
		h.trigger_on = t_on

func _grab(h: HandState) -> void:
	if h.held or state != "play": return
	var best: RigidBody3D = null
	var bd := 1e9
	for b in G.props_near(h.pos, 0.012):
		if b is RigidBody3D and G.map.can_grab(b) and not G.map.holds.has(b):
			var d: float = (b as Node3D).global_position.distance_to(h.pos)
			if d < bd: bd = d; best = b
	if best == null:
		if G.doors and G.doors.try_grab(h): return
		return
	if G.town and not G.town.may_take(best):
		return
	if G.map.grab(best, h.socket, true):
		h.held = best
		h.planted = false
		G.sfx("pop", h.pos, -8.0, 1.3)
		if G.tools: G.tools.on_pickup(self, h, best)
		if G.net: G.net.held_changed(h.i, best)

func drop(h: HandState) -> void:
	if not h.held: return
	var b := h.held
	h.held = null
	if G.tools: G.tools.on_drop(self, h, b)
	if G.map.holds.has(b):
		G.map.release(b, h.vel.limit_length(3.0) + vel, Vector3.ZERO)
	if G.net: G.net.held_changed(h.i, null)

func _use(h: HandState, down: bool) -> void:
	if state != "play" or not G.tools: return
	if down: G.tools.use_down(self, h)
	else: G.tools.use_up(self, h)

func _desktop_grab() -> void:
	var h := hands[1]
	if h.held:
		drop(h)
		return
	# nearest prop in front of you within reach
	var best: RigidBody3D = null
	var bd := 1e9
	for b in G.props_near(pos + look_dir() * 0.04, 0.06):
		if b is RigidBody3D and G.map.can_grab(b) and not G.map.holds.has(b):
			var d: float = (b as Node3D).global_position.distance_to(pos + look_dir() * 0.04)
			if d < bd: bd = d; best = b
	if best == null:
		if G.doors and G.doors.try_grab(h): return
		G.toast("Nothing to grab here", 1.2)
		return
	if G.town and not G.town.may_take(best): return
	if G.map.grab(best, h.socket, false):
		h.held = best
		G.sfx("pop", h.pos, -8.0, 1.3)
		if G.tools: G.tools.on_pickup(self, h, best)
		if G.net: G.net.held_changed(h.i, best)

func holding(label: String) -> HandState:
	for h in hands:
		if h.held and String(h.held.get_meta("label", "")) == label: return h
	return null

func is_moving() -> bool:
	if playing_dead: return false
	var v := vel.length()
	for h in history: v = maxf(v, h.length())
	for h in hands: v = maxf(v, h.vel.length() * 0.25)
	return v > 0.04

# ---------------------------------------------------------------- caught by the kid
func catch_in(jar_pos: Vector3) -> void:
	if state != "play": return
	for h in hands:
		if h.held: drop(h)
	state = "caught"
	playing_dead = false
	pos = jar_pos
	vel = Vector3.ZERO
	G.toast("The kid dropped you in the rescue jar!", 4.0)

func free_from_jar() -> void:
	if state != "caught": return
	state = "play"
	pos += Vector3(0.12, 0.05, 0.0)
	G.toast("A teammate freed you!", 3.0)

func _hold_in_jar() -> void:
	if G.kid: pos = G.kid.jar_point()
	for h in hands:
		h.planted = false
		h.pos = pos + (h.target - pos).limit_length(0.03)

# ---------------------------------------------------------------- third person body (desktop)
func _update_body_visual() -> void:
	var want := third_person and not G.xr_active
	if want and body_visual == null and G.game.has_method("make_body"):
		body_visual = G.game.make_body(G.color)
		add_child(body_visual)
		body_visual.top_level = true
	if body_visual:
		body_visual.visible = want
		if want:
			var lie := Basis(Vector3.RIGHT, -PI / 2) if playing_dead else Basis()
			body_visual.global_transform = Transform3D(_yaw_basis() * lie, pos - Vector3.UP * G.BODY_R)

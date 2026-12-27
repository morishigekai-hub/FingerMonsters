## The five hinged doors. Grab a door (grip) to swing it with your hand, push it with your hands,
## yank it open with the grappling reel. The kid opens and closes them too.
extends Node

const START_SHUT := ["Brick town", "Railway", "Jurassic", "Front entry"]
var doors := {}        # short name -> {body, open, closed, a}
var holds := {}        # hand index -> {door, grab_angle, door_angle}

func _ready() -> void:
	G.doors = self
	for body in G.map.hinges:
		var nm := String(body.name)
		var key := ""
		for k in ["Brick town", "Railway", "Jurassic", "Front entry", "Bathroom"]:
			if nm.contains(k): key = k
		if key == "": continue
		var d: Dictionary = G.map.hinges[body]
		doors[key] = {"body": body, "open": d.open, "closed": d.closed}
		if START_SHUT.has(key): body.rotation.y = d.closed
		(body as AnimatableBody3D).sync_to_physics = true

func amount(key: String) -> float:
	var d: Dictionary = doors.get(key, {})
	if d.is_empty(): return 1.0
	var span: float = d.open - d.closed
	return clampf((d.body.rotation.y - d.closed) / span, 0.0, 1.0) if absf(span) > 0.001 else 1.0

func is_open(key: String) -> bool:
	return amount(key) > 0.45

func set_open(key: String, open: bool) -> void:
	if doors.has(key):
		G.map.set_door_open(doors[key].body, open)
		if G.net: G.net.door_changed(key, 1.0 if open else 0.0)

func set_amount(key: String, a: float) -> void:
	if not doors.has(key): return
	var d: Dictionary = doors[key]
	if G.map.hinges[d.body].tween: G.map.hinges[d.body].tween.kill()
	d.body.rotation.y = lerpf(d.closed, d.open, clampf(a, 0.0, 1.0))

func key_of(body) -> String:
	for k in doors:
		if doors[k].body == body: return k
	return ""

## The grappling reel hooked a door.
func yank(body) -> bool:
	var k := key_of(body)
	if k == "": return false
	set_open(k, true)
	G.toast("You yanked the door open!", 2.0)
	if k == "Front entry": G.goal("front_door")
	return true

## A grip near a door holds it, so the door follows your hand.
func try_grab(h) -> bool:
	if not G.xr_active:
		# on a computer, G next to a door swings it open or shut
		for k in doors:
			if (doors[k].body as Node3D).global_position.distance_to(G.player.pos) < 0.5 or not G.overlap(G.player.pos + G.player.look_dir() * 0.04, 0.03, G.L_FURNITURE).is_empty() and G.overlap(G.player.pos + G.player.look_dir() * 0.04, 0.03, G.L_FURNITURE).collider == doors[k].body:
				set_open(k, not is_open(k))
				if k == "Front entry" and is_open(k): G.goal("front_door")
				return true
		return false
	for k in doors:
		var body: Node3D = doors[k].body
		var o := G.overlap(h.pos, 0.012, G.L_FURNITURE)
		if not o.is_empty() and o.collider == body:
			holds[h.i] = {"door": k, "grab": _angle_to(body, h.pos), "start": body.rotation.y}
			G.sfx("click", h.pos, -6.0)
			return true
	return false

func _angle_to(body: Node3D, p: Vector3) -> float:
	var parent := body.get_parent() as Node3D
	var local := parent.global_transform.affine_inverse() * p - body.position
	return atan2(-local.z, local.x)

func hand_on(h) -> void:
	# pushing hard into a door swings it a little, so you can shove a door open
	var k := key_of(h.collider)
	if k == "": return
	var into: float = (h.point - h.target).dot(h.normal)
	if into < -0.004:
		var d: Dictionary = doors[k]
		var side := signf(h.normal.dot((d.body as Node3D).global_basis.z))
		var step := clampf(-into * 6.0, 0.0, 0.03) * side * signf(d.open - d.closed)
		d.body.rotation.y = clampf(d.body.rotation.y + step, minf(d.closed, d.open), maxf(d.closed, d.open))

func _physics_process(_dt: float) -> void:
	if not G.player: return
	for i in holds.keys():
		var h = G.player.hands[i]
		var released: bool = (G.xr_active and h.grip < 0.4) or (not G.xr_active and not Input.is_action_pressed("grab")) or G.player.state != "play"
		var hold: Dictionary = holds[i]
		var d: Dictionary = doors[hold.door]
		if released or (d.body as Node3D).global_position.distance_to(h.pos) > 1.2:
			holds.erase(i)
			continue
		var a: float = hold.start + (_angle_to(d.body, h.target) - hold.grab)
		d.body.rotation.y = clampf(a, minf(d.closed, d.open), maxf(d.closed, d.open))
		if hold.door == "Front entry" and amount("Front entry") > 0.4: G.goal("front_door")

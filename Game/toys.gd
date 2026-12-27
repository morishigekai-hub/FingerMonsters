## The North Line train runs round its oval and the Snap City crane lifts its pallet. Both are solid
## and carry you if you stand on them.
extends Node

const CENTER := Vector2(6.517, -8.174)
const RX := 0.794
const RY := 1.114
const SPACING := 0.258
const SPEED := 0.15          # radians per second round the oval
var a := 4.944
var cars: Array = []         # {body, i, yaw_off, y}
var crane: AnimatableBody3D
var crane_y := 0.0
var crane_t := 0.0
var riding := false

func _ready() -> void:
	G.toys = self
	var names := ["Locomotive 05"]
	for i in range(1, 6): names.append("Passenger carriage %d" % i)
	for i in names.size():
		var m := G.map.house.find_child(names[i], true, false) as Node3D
		if m == null: continue
		var body := _make_moving(m, "Train car")
		var p := _point(a - SPACING * i)
		var t := _tangent(a - SPACING * i)
		var yaw := body.global_basis.get_euler().y
		cars.append({"body": body, "i": i, "off": yaw - atan2(t.x, t.z), "y": body.global_position.y, "dp": Vector2(body.global_position.x, body.global_position.z) - p})
	var pulley := G.map.house.find_child("Crane • pulley and sling", true, false) as Node3D
	if pulley:
		crane = _make_moving(pulley, "Crane pallet")
		crane_y = crane.global_position.y

## Swaps the static collision the map gave a mesh for a moving body that carries riders.
func _make_moving(m: Node3D, label: String) -> AnimatableBody3D:
	for c in m.get_children():
		if c is StaticBody3D: c.queue_free()
	var body := AnimatableBody3D.new()
	body.name = label
	body.collision_layer = G.L_FURNITURE
	body.collision_mask = G.L_LOOSE
	body.sync_to_physics = false     # on by default, and while on a new position only lands on the next physics step
	var cs := CollisionShape3D.new()
	var mi := m as MeshInstance3D
	if mi and mi.mesh:
		cs.shape = mi.mesh.create_convex_shape(true, true)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(0.05, 0.03, 0.1)
		cs.shape = box
	body.add_child(cs)
	G.game.add_child(body)
	body.global_transform = Transform3D(m.global_basis.orthonormalized(), m.global_position)
	m.reparent(body, true)
	cs.transform = m.transform
	# only now, once it's in place: with physics sync on, a new position applies on the next physics step
	body.sync_to_physics = true
	return body

func _point(t: float) -> Vector2:
	return CENTER + Vector2(RX * cos(t), -RY * sin(t))

func _tangent(t: float) -> Vector3:
	return Vector3(-RX * sin(t), 0.0, -RY * cos(t)).normalized()

func _physics_process(dt: float) -> void:
	a += SPEED * dt
	for c in cars:
		var t: float = a - SPACING * c.i
		var p := _point(t) + (c.dp as Vector2)
		var tan := _tangent(t)
		var body: AnimatableBody3D = c.body
		body.global_transform = Transform3D(Basis(Vector3.UP, atan2(tan.x, tan.z) + c.off), Vector3(p.x, c.y, p.y))
	if crane:
		# up, wait, down, wait: a 14 second cycle lifting the pallet 30 cm
		crane_t = fmod(crane_t + dt, 14.0)
		var lift := 0.0
		if crane_t < 5.0: lift = smoothstep(0.0, 5.0, crane_t)
		elif crane_t < 7.0: lift = 1.0
		elif crane_t < 12.0: lift = 1.0 - smoothstep(7.0, 12.0, crane_t)
		var gp := crane.global_position
		gp.y = crane_y + lift * 0.3
		crane.global_position = gp
	if G.player and G.player.grounded and G.player.ground_collider is AnimatableBody3D:
		var n := String(G.player.ground_collider.name)
		if n == "Train car" and not riding:
			riding = true
			G.goal("train")
			G.toast("All aboard the North Line!", 2.0)
		elif n == "Crane pallet": G.goal("crane")
	elif riding and G.player and not G.player.grounded:
		riding = false

## Seven toy capsules are hidden round the house. Open one (trigger while holding it) and a new
## monster comes out for the menu.
extends Node

var opened := 0

func _ready() -> void:
	G.capsules = self

func open(p, h) -> void:
	var body: RigidBody3D = h.held
	if body == null: return
	var at := body.global_position
	p.drop(h)
	body.visible = false
	body.freeze = true
	body.collision_layer = 0
	body.remove_from_group("fm_pickup")
	opened += 1
	_confetti(at)
	G.sfx("pop", at, 0.0, 1.0)
	G.sfx("chime", at, -6.0)
	var k := G.unlock_next()
	if k != "":
		G.toast("A new monster popped out: %s! Pick it from the menu." % G.MONSTERS[k][1], 4.5)
	else:
		G.toast("Capsule %d of 7 opened. You've found every monster!" % opened, 3.0)
	G.goal("capsule")
	if G.net: G.net.event("capsule")

func _confetti(at: Vector3) -> void:
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.amount = 40
	c.lifetime = 1.4
	c.explosiveness = 0.95
	c.direction = Vector3.UP
	c.spread = 70.0
	c.initial_velocity_min = 0.2
	c.initial_velocity_max = 0.45
	c.gravity = Vector3(0, -0.6, 0)
	c.scale_amount_min = 0.002
	c.scale_amount_max = 0.004
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	c.mesh = q
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	var grad := Gradient.new()
	grad.set_color(0, Color("ff5a5f"))
	grad.set_color(1, Color("3ec7ff"))
	grad.add_point(0.5, Color("ffd166"))
	c.color_initial_ramp = grad
	G.game.add_child(c)
	c.global_position = at
	c.emitting = true
	get_tree().create_timer(2.0).timeout.connect(c.queue_free)

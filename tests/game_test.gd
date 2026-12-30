## Plays through the main systems headless on the real map.
## godot --headless --fixed-fps 90 --path . --script tests/game_test.gd
extends SceneTree

var G
var fails := 0

func _initialize():
	var game = load("res://Game/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("run")

func wait(n: int) -> void:
	for i in n: await physics_frame

func check(ok: bool, label: String, extra := "") -> void:
	print(("OK   " if ok else "FAIL ") + label + ("  " + extra if extra != "" else ""))
	if not ok: fails += 1

func put(p: Vector3, yaw := 0.0) -> void:
	G.player.respawn_at(Transform3D(Basis(), p))
	G.player.yaw = yaw
	await wait(20)

func item(label: String) -> RigidBody3D:
	for b in G.map.items.values():
		if String(b.get_meta("label", "")) == label: return b
	return null

func run():
	await wait(3)
	G = root.get_node("G")
	G.game.begin("")
	G.ui.close_menu()
	G.kid.timer = 9999.0
	var p = G.player
	await wait(60)
	check(p.grounded and absf(p.pos.y - 0.025) < 0.004, "rests on the floor", str(p.pos))
	# each arm runs from its shoulder to its hand
	var h0 = p.hands[0]
	var ends: Array = h0.visual.arm_ends()
	var sh: Vector3 = p.pos + p._look_basis() * p.SHOULDER[0]
	var near_sh: float = minf(ends[0].distance_to(sh), ends[1].distance_to(sh))
	var near_hand: float = minf(ends[2].distance_to(h0.pos), ends[3].distance_to(h0.pos))
	var elbow_joined: float = minf(ends[0].distance_to(ends[2]), minf(ends[1].distance_to(ends[2]), minf(ends[0].distance_to(ends[3]), ends[1].distance_to(ends[3]))))
	check(near_sh < 0.0005 and near_hand < 0.008 and elbow_joined < 0.0005, "arms join shoulder, elbow and hand", "%.4f %.4f %.4f" % [near_sh, near_hand, elbow_joined])

	# crawl forward with W
	await put(Vector3(2.2, 0.03, -6.9), 0.0)
	var a: Vector3 = p.pos
	Input.action_press("move_forward")
	await wait(270)
	Input.action_release("move_forward")
	var moved := Vector2(p.pos.x - a.x, p.pos.z - a.z).length()
	check(moved > 0.25, "crawls forward with W", "%.2f m in 3 s" % moved)

	# hop
	await put(Vector3(2.2, 0.03, -6.9))
	p.hop()
	await wait(12)
	check(p.pos.y > 0.06, "hops", "%.3f" % p.pos.y)
	await wait(120)

	# grab and drop the flashlight
	var fl := item("Flashlight")
	await put(fl.global_position + Vector3(0, 0.03, 0.045), 0.0)
	p.pitch = -0.6
	await wait(5)
	p._desktop_grab()
	await wait(10)
	check(p.hands[1].held == fl, "grabs the flashlight")
	check(G.goals_done.has("flashlight"), "flashlight goal")
	p._use(p.hands[1], true)
	await wait(3)
	check(G.tools.lights.has(1) and G.tools.lights[1].visible, "flashlight turns on")
	p._desktop_grab()
	await wait(10)
	check(p.hands[1].held == null, "drops it")

	# the reel is locked until the robber is caught
	var reel := item("Grappling reel")
	check(not G.town.may_take(reel), "reel locked before the robber")
	await put(G.town.robber.global_position + Vector3(0, 0.03, 0.02))
	await wait(5)
	check(G.town.robber_caught, "catches the robber by touching him")
	check(G.town.may_take(reel), "reel unlocked")

	# grapple up onto the Snap City bed's blanket edge (or whatever is ahead)
	await put(reel.global_position + Vector3(0, 0.03, 0.04), 0.0)
	p.pitch = -0.7
	await wait(5)
	p._desktop_grab()
	await wait(5)
	check(p.hands[1].held == reel, "holds the reel")
	await put(Vector3(1.0, 0.03, -6.6), PI * 0.5)
	p.hands[1].held = reel
	# aim at something tall nearby: scan for a hook point
	var hooked := false
	for ang in range(0, 360, 20):
		p.yaw = deg_to_rad(ang)
		p.pitch = 0.5
		await wait(2)
		p._use(p.hands[1], true)
		if not G.tools.hook.is_empty():
			hooked = true
			break
	check(hooked, "grapple hooks something", str(G.tools.hook.get("point", "")))
	if hooked:
		var y0: float = p.pos.y
		await wait(200)
		check(p.pos.y > y0 + 0.08, "reels up", "%.3f -> %.3f" % [y0, p.pos.y])
		p._use(p.hands[1], false)
		G.tools._release_hook()
	p.drop(p.hands[1])
	await wait(150)

	# doors
	G.doors.set_open("Brick town", true)
	await wait(70)
	check(G.doors.is_open("Brick town"), "bedroom door opens")
	G.doors.set_open("Brick town", false)
	await wait(70)
	check(not G.doors.is_open("Brick town"), "and closes")

	# Lou is solid: stand where she walks and see if she shoves you
	check(G.lou.parts.size() >= 8, "Lou has colliders", str(G.lou.parts.size()))
	G.map.anim.seek(26.0, true)
	await wait(2)
	var head: Vector3 = G.lou.head_position()
	await put(Vector3(head.x + 0.35, 0.03, -5.06))
	var start: Vector3 = p.pos
	await wait(360)
	check(p.pos.distance_to(start) > 0.05, "Lou bumps you as she passes", str(start) + " -> " + str(p.pos))

	# ride the train
	var car: Node3D = G.toys.cars[2].body
	await put(car.global_position + Vector3(0, 0.25, 0))
	var c0: Vector3 = p.pos
	await wait(180)
	check(p.pos.distance_to(c0) > 0.15 and p.pos.y > 0.04, "rides the train", str(c0) + " -> " + str(p.pos))

	# the kid visits your room; moving in view gets you caught
	await put(Vector3(2.17, 0.03, -6.9), 0.0)
	G.kid.timer = 0.0
	var opened := false
	for i in 30 * 90:
		await physics_frame
		if G.kid.phase == "look" or G.kid.phase == "enter":
			Input.action_press("move_forward")
		if G.doors.is_open("Brick town"): opened = true
		if p.state == "caught": break
	Input.action_release("move_forward")
	check(opened, "the kid opens the bedroom door")
	check(p.state == "caught", "caught when moving in front of the kid", G.kid.phase)
	p.respawn()
	await wait(30)
	check(p.state == "play", "respawns")

	# open a capsule
	var cap := item("Capsule")
	var before: int = G.unlocked().size()
	await put(cap.global_position + Vector3(0, 0.03, 0.04), 0.0)
	p.pitch = -0.7
	await wait(5)
	p._desktop_grab()
	await wait(5)
	if p.hands[1].held == cap:
		p._use(p.hands[1], true)
		await wait(5)
	check(G.unlocked().size() > before or G.unlocked().size() == G.MONSTERS.size(), "capsule unlocks a monster", str(G.unlocked()))

	# escape: the porch
	await put(Vector3(4.55, 0.06, 0.7))
	await wait(30)
	check(G.goals_done.has("porch"), "reaching the porch wins")
	print("GAME TEST failures=", fails)
	quit(fails)

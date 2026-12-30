## Snap City: the townspeople and their favours, the robber on Main Street, and your teammates.
extends Node

const LINES := {
	"Officer": ["A robber is loose on Main Street! Catch him and I'll lend you my grappling reel.", "Thanks for catching him! Aim the reel at fabric or a top edge and squeeze the trigger to reel in."],
	"Pilot": ["Going somewhere high? Take my parachute pack. Hold the trigger while you fall.", "Happy landings!"],
	"Builder": ["Here, borrow my ladder. Lean it on something tall and climb.", "Ladders lean best on furniture."],
	"Shopkeeper": ["Bring me something lost under a bed, like a marble, and I'll trade you my brick blaster.", "Pull the trigger to fire bricks. Pew pew!"],
	"Firefighter": ["Rubber bands are on the sketchbooks. Pull one back and let go to fling yourself!", "Watch out for Lou. That cat walks the whole house!"],
}
const TEAM_LINES := ["Psst! The grappling reel is at the police station.", "Shh, I think I hear the kid.", "Climb the blanket, it's grippy!", "The front door opens onto the porch!", "Have you seen the train next door?", "Mind Lou, she's coming through!", "Footsteps! Play dead!"]
const LOST := ["Marble", "Toy ball", "Key ring", "Toy mouse", "Ball of wool"]

var npcs := {}          # name -> {node, label, cool, talked}
var teammates := {}     # colour -> {node, label, cool}
var robber: Node3D
var robber_caught := false
var robber_x := 2.4
var robber_dir := 1.0
var robber_walk := 0.0
var talked := {}
var traded := false

func _ready() -> void:
	G.town = self
	for key in G.map.residents:
		var who := String(key).trim_prefix("Resident_")
		var anchor: Node3D = G.map.residents[key]
		var fig: Node3D = G.game.townsperson(who)
		if fig == null: continue
		anchor.add_child(fig)
		fig.position = Vector3.ZERO
		var label := _bubble(anchor, 0.09)
		npcs[who] = {"node": anchor, "label": label, "cool": 0.0}
	_build_robber()
	var reel := _item("Grappling reel")
	if reel: reel.set_meta("locked", true)

func _bubble(parent: Node3D, height: float) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.00011
	l.font_size = 40
	l.outline_size = 10
	l.width = 900.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector3(0, height, 0)
	l.no_depth_test = true
	l.visible = false
	parent.add_child(l)
	return l

func say(who: Dictionary, text: String, seconds := 5.0) -> void:
	who.label.text = text
	who.label.visible = true
	who.hide_at = G.time + seconds
	G.sfx("chime", (who.node as Node3D).global_position, -14.0, 1.6)

func _item(label: String) -> RigidBody3D:
	for body in G.map.items.values():
		if String(body.get_meta("label", "")) == label: return body
	return null

func arrange_team() -> void:
	for t in teammates.values(): t.node.queue_free()
	teammates.clear()
	for k in ["green", "yellow", "red", "blue"]:
		if k == G.color: continue
		if G.net and G.net.color_taken(k): continue
		var spawn_key := "Spawn_0%d" % G.SPAWN_OF[k]
		if not G.map.spawns.has(spawn_key): continue
		var fig: Node3D = G.game.make_body(k)
		G.game.add_child(fig)
		fig.global_position = (G.map.spawns[spawn_key] as Node3D).global_position
		fig.rotation.y = PI
		teammates[k] = {"node": fig, "label": _bubble(fig, 0.07), "cool": randf_range(4.0, 12.0)}

func remove_teammate(k: String) -> void:
	if teammates.has(k):
		teammates[k].node.queue_free()
		teammates.erase(k)

## Items you can't take yet.
func may_take(body) -> bool:
	var label := String(body.get_meta("label", ""))
	if label == "Grappling reel" and not robber_caught:
		G.toast("The officer keeps the grappling reel until you catch the robber on Main Street.", 3.5)
		if npcs.has("Officer"): say(npcs["Officer"], LINES["Officer"][0])
		return false
	if label == "Parachute pack" and not talked.has("Pilot"):
		G.toast("That's the pilot's parachute. Go and ask the pilot first.", 3.0)
		return false
	return true

var robber_legs: Array[Node3D] = []
var robber_arms: Array[Node3D] = []

## A minifigure robber: striped jumper, black trousers, beanie, eye mask and a swag bag over his shoulder.
func _build_robber() -> void:
	robber = Node3D.new()
	robber.name = "Robber"
	G.game.add_child(robber)
	var black := Shapes.mat(Color("1c1c24"), 0.35)
	var white := Shapes.mat(Color("f2f2f2"), 0.35)
	var yellow := Shapes.mat(Color("f6c94a"), 0.3)
	var sack := Shapes.mat(Color("9b8a64"), 0.9)
	var grey := Shapes.mat(Color("34343c"), 0.5)
	# legs swing from the hips
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.0039 * side, 0.0125, 0)
		robber.add_child(leg)
		Shapes.box(leg, Vector3(0.0072, 0.0112, 0.0076), black, Vector3(0, -0.0058, 0.0002))
		Shapes.box(leg, Vector3(0.0072, 0.0034, 0.0026), black, Vector3(0, -0.0097, -0.0046))
		robber_legs.append(leg)
	Shapes.box(robber, Vector3(0.0156, 0.0032, 0.0078), black, Vector3(0, 0.0138, 0))
	# striped jumper: slices of a narrowing torso
	var y0 := 0.0154
	var h := 0.0132
	var n := 6
	for i in n:
		var a := float(i) / n
		var b := float(i + 1) / n
		var wa: float = lerpf(0.0078, 0.0059, a)
		var wb: float = lerpf(0.0078, 0.0059, b)
		Shapes.frustum(robber, Vector2(wa, 0.0038), Vector2(wb, 0.0038), h / n, black if i % 2 == 0 else white, Vector3(0, y0 + h * (a + b) * 0.5, 0))
	# arms with yellow claw hands
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.0066 * side, 0.0262, 0)
		arm.rotation = Vector3(0, 0, 0.32 * side)
		robber.add_child(arm)
		Shapes.sphere(arm, 0.0024, black, Vector3.ZERO)
		Shapes.cylinder(arm, 0.0021, 0.0023, 0.0085, black, Vector3(0, -0.0045, -0.0006), Vector3(-0.25, 0, 0))
		Shapes.cylinder(arm, 0.0014, 0.0014, 0.0016, yellow, Vector3(0, -0.0094, -0.0018), Vector3(-0.25, 0, 0))
		Shapes.torus(arm, 0.0008, 0.0021, yellow, Vector3(0, -0.0113, -0.0026), Vector3(0.2, PI / 2, PI / 2))
		robber_arms.append(arm)
	# head: neck, yellow head, mask with eyes, a smirk, and a beanie
	Shapes.cylinder(robber, 0.0024, 0.0024, 0.0016, yellow, Vector3(0, 0.0292, 0))
	Shapes.cylinder(robber, 0.0049, 0.0049, 0.0088, yellow, Vector3(0, 0.0344, 0), Vector3.ZERO, Vector3.ONE, 24)
	Shapes.cylinder(robber, 0.00505, 0.00505, 0.0022, black, Vector3(0, 0.0352, 0), Vector3.ZERO, Vector3.ONE, 24)
	for side in [-1.0, 1.0]:
		Shapes.sphere(robber, 0.00085, white, Vector3(0.0017 * side, 0.0352, -0.0048), Vector3(1, 1, 0.6))
		Shapes.sphere(robber, 0.00045, black, Vector3(0.0017 * side, 0.0352, -0.00535))
	Shapes.box(robber, Vector3(0.0026, 0.00045, 0.0004), black, Vector3(0.0006, 0.0322, -0.0049), Vector3(0, 0, 0.18))
	Shapes.box(robber, Vector3(0.0009, 0.0011, 0.0003), grey, Vector3(-0.0021, 0.0326, -0.0048))
	Shapes.cylinder(robber, 0.0054, 0.0054, 0.0024, grey, Vector3(0, 0.0384, 0), Vector3.ZERO, Vector3.ONE, 24)
	Shapes.sphere(robber, 0.0052, black, Vector3(0, 0.0393, 0), Vector3(1, 0.62, 1), 20)
	# the swag bag, slung over one shoulder
	Shapes.sphere(robber, 0.0071, sack, Vector3(0.0035, 0.0285, 0.0086), Vector3(1, 1.12, 0.92))
	Shapes.cylinder(robber, 0.0013, 0.0019, 0.003, sack, Vector3(0.0035, 0.0372, 0.0086))
	Shapes.cylinder(robber, 0.0005, 0.0005, 0.011, sack, Vector3(0.0046, 0.0335, 0.0045), Vector3(0.55, 0, -0.35))
	var tag := Label3D.new()
	tag.text = "$"
	tag.font_size = 64
	tag.pixel_size = 0.00009
	tag.outline_size = 0
	tag.modulate = Color("2d4a1e")
	tag.position = Vector3(0.0035, 0.0285, 0.0152)
	robber.add_child(tag)
	robber.global_position = Vector3(robber_x, 0.012, -8.33)

func catch_robber() -> void:
	if robber_caught: return
	robber_caught = true
	var reel := _item("Grappling reel")
	if reel: reel.remove_meta("locked")
	if npcs.has("Officer"):
		robber.global_position = (npcs["Officer"].node as Node3D).global_position + Vector3(0.05, 0, 0.02)
		say(npcs["Officer"], "You caught him! The grappling reel is yours. It's by the police station.")
	G.sfx("chime", robber.global_position, -4.0)
	G.toast("Robber caught! Grab the grappling reel from the police station.", 4.0)
	G.goal("robber")
	if G.net: G.net.event("robber")

func _physics_process(dt: float) -> void:
	if not G.player: return
	var me: Vector3 = G.player.pos
	for who in npcs:
		var n: Dictionary = npcs[who]
		n.cool = maxf(0.0, n.cool - dt)
		if n.label.visible and G.time > n.get("hide_at", 0.0): n.label.visible = false
		var d := (n.node as Node3D).global_position.distance_to(me)
		if d < 0.16 and n.cool <= 0.0:
			n.cool = 12.0
			var first := not talked.has(who)
			talked[who] = true
			var lines: Array = LINES.get(who, ["Hello, little monster!"])
			var text: String = lines[0]
			if who == "Officer" and robber_caught: text = lines[1]
			elif who == "Shopkeeper" and traded: text = lines[1]
			elif not first and who != "Officer" and who != "Shopkeeper": text = lines[1]
			say(n, text)
			if first and who == "Builder" and G.tools: G.tools.spawn_ladder((n.node as Node3D).global_position + Vector3(0.06, 0.0, 0.05))
			if first and who == "Pilot": G.goal("parachute_ok")
	for k in teammates:
		var t: Dictionary = teammates[k]
		t.cool -= dt
		if t.label.visible and G.time > t.get("hide_at", 0.0): t.label.visible = false
		if t.cool <= 0.0 and (t.node as Node3D).global_position.distance_to(me) < 0.6:
			t.cool = randf_range(14.0, 26.0)
			say({"label": t.label, "node": t.node, "hide_at": 0.0}, TEAM_LINES[randi() % TEAM_LINES.size()], 4.0)
			t.hide_at = G.time + 4.0
	_robber_step(dt, me)
	_trade_check()

func _robber_step(dt: float, me: Vector3) -> void:
	if robber_caught or robber == null: return
	var flee := robber.global_position.distance_to(me) < 0.14
	if flee: robber_dir = signf(robber.global_position.x - me.x) if absf(robber.global_position.x - me.x) > 0.005 else robber_dir
	robber_x += robber_dir * (0.11 if flee else 0.045) * dt
	if robber_x > 3.2: robber_x = 3.2; robber_dir = -1.0
	if robber_x < 1.5: robber_x = 1.5; robber_dir = 1.0
	robber_walk += dt * (14.0 if flee else 7.0)
	robber.global_position = Vector3(robber_x, 0.012 + absf(sin(robber_walk)) * 0.0012, -8.33)
	robber.rotation.y = -PI / 2 * robber_dir
	var swing := sin(robber_walk) * (0.75 if flee else 0.5)
	if robber_legs.size() == 2:
		robber_legs[0].rotation.x = swing
		robber_legs[1].rotation.x = -swing
		robber_arms[0].rotation.x = -swing * 0.8
		robber_arms[1].rotation.x = swing * 0.8
	var rp := robber.global_position + Vector3(0, 0.02, 0)
	if rp.distance_to(me) < 0.04: catch_robber(); return
	for h in G.player.hands:
		if rp.distance_to(h.pos) < 0.022: catch_robber(); return

func robber_hit(p: Vector3) -> bool:
	if robber_caught or robber == null: return false
	if p.distance_to(robber.global_position + Vector3(0, 0.02, 0)) < 0.03:
		catch_robber()
		return true
	return false

func _trade_check() -> void:
	if traded or not npcs.has("Shopkeeper"): return
	var shop: Vector3 = (npcs["Shopkeeper"].node as Node3D).global_position
	for h in G.player.hands:
		if h.held and LOST.has(String(h.held.get_meta("label", ""))) and h.held.global_position.distance_to(shop) < 0.09:
			var gift: RigidBody3D = h.held
			G.player.drop(h)
			gift.visible = false
			gift.freeze = true
			gift.collision_layer = 0
			gift.remove_from_group("fm_pickup")
			traded = true
			say(npcs["Shopkeeper"], "A lost %s! Here's my brick blaster. Pull the trigger to fire." % String(gift.get_meta("label")).to_lower())
			if G.tools: G.tools.spawn_blaster(shop + Vector3(0.05, 0.0, 0.05))
			G.goal("trade")
			return

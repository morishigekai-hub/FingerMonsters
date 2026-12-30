## Shared state for the whole game: tuning, the monsters, rooms, save data, sounds and messages.
## Autoloaded as G.
extends Node

signal goal_done(id: String)
signal message(text: String, seconds: float)

# ---------- tuning (metres and seconds; the house is real size and you are 5 cm tall) ----------
const BODY_R := 0.025          # your head-body ball
const HAND_R := 0.005
const ARM_MAX := 0.085         # how far a hand reaches from the body
const GRAVITY := 4.2           # lighter than 9.8 so tiny jumps feel floaty, like the web version
const MAX_FALL := 4.0
const AIR_DRAG := 0.3
const GROUND_DRAG := 5.0
const JUMP_MULT := 1.3
const MAX_JUMP := 1.8
const MIN_LAUNCH := 0.25
const HOP_SPEED := 1.2
const XR_SCALE := 1.0 / 20.0   # in the headset one real metre is 5 cm here: the floor sits about hip-deep, Gorilla Tag style
# In the headset, physics matches what you see at that scale (Gorilla Tag feel); on a computer it stays snappy.
const VR_TUNE := {"gravity": 0.55, "max_fall": 1.2, "air_drag": 0.15, "ground_drag": 4.0, "jump_mult": 1.5, "max_jump": 0.45, "min_launch": 0.012, "hop": 0.3, "hop_forward": 0.06, "release": 0.6}
const DESK_TUNE := {"gravity": GRAVITY, "max_fall": MAX_FALL, "air_drag": AIR_DRAG, "ground_drag": GROUND_DRAG, "jump_mult": JUMP_MULT, "max_jump": MAX_JUMP, "min_launch": MIN_LAUNCH, "hop": HOP_SPEED, "hop_forward": 0.35, "release": 1.6}
const GRAPPLE_RANGE := 2.8
const REEL_SPEED := 0.95
# collision layers used by the map: 1 scenery, 2 loose props, 4 doors and other moving furniture
const L_SCENERY := 1
const L_LOOSE := 2
const L_FURNITURE := 4
const WORLD_MASK := L_SCENERY | L_FURNITURE
const ALL_MASK := L_SCENERY | L_LOOSE | L_FURNITURE

# ---------- the monsters: colour, name, figure in Characters.glb, tint ----------
const MONSTERS := {
	"green": [Color("76ec25"), "Goober Goblin", "Goober Goblin", false],
	"yellow": [Color("ffda0c"), "Lemon", "Lemon", false],
	"blue": [Color("2878ff"), "Bluebell", "Bluebell", false],
	"red": [Color("fa313d"), "Ember", "Ember", false],
	"purple": [Color("b05cff"), "Purple Puff", "Goober Goblin", true],
	"teal": [Color("1fd6c0"), "Teal Twist", "Bluebell", true],
	"orange": [Color("ff8a1f"), "Orange Pop", "Ember", true],
	"lime": [Color("b6f23a"), "Lime Fizz", "Lemon", true],
	"gold": [Color("f5c21b"), "Goldie", "Lemon", true],
	"pink": [Color("ff6fc2"), "Bubblegum", "Goober Goblin", true],
}
const STARTERS := ["green", "yellow", "blue", "red"]
const SPAWN_OF := {"green": 1, "yellow": 2, "red": 3, "blue": 4}
const UNLOCK_ORDER := ["purple", "teal", "orange", "lime", "gold", "pink", "purple"]

# rooms from Map-notes.json: name, x min, x max, z min, z max
const ROOMS := [["Snap City bedroom", 0.0, 4.3, -10.0, -5.8], ["North Line bedroom", 4.3, 8.6, -10.0, -5.8], ["Dino Valley bedroom", 8.6, 12.9, -10.0, -5.8],
	["hall", 0.0, 12.9, -5.8, -4.2], ["living room", 0.0, 5.4, -4.2, 0.0], ["kitchen", 5.4, 9.9, -4.2, 0.0], ["bathroom", 9.9, 12.9, -4.2, 0.0]]

# ---------- links filled in by the game ----------
var game: Node3D
var map: Node3D
var player: Node3D
var kid: Node3D
var ui: Node
var net: Node
var town: Node
var tools: Node
var toys: Node
var lou: Node
var doors: Node
var capsules: Node
var xr_active := false
var color := "green"
var time := 0.0
var goals_done := {}

# ---------- save data ----------
var save := ConfigFile.new()
const SAVE_PATH := "user://finger_monsters.cfg"

func _ready() -> void:
	save.load(SAVE_PATH)
	color = save.get_value("player", "color", "green")
	if not MONSTERS.has(color): color = "green"

func _process(dt: float) -> void:
	time += dt

func unlocked() -> Array:
	var list: Array = STARTERS.duplicate()
	for k in save.get_value("player", "unlocked", []):
		if MONSTERS.has(k) and not list.has(k): list.append(k)
	return list

func unlock_next() -> String:
	var have := unlocked()
	for k in UNLOCK_ORDER:
		if not have.has(k):
			var got: Array = save.get_value("player", "unlocked", [])
			got.append(k)
			save.set_value("player", "unlocked", got)
			save.save(SAVE_PATH)
			return k
	return ""

func set_color(k: String) -> void:
	color = k
	save.set_value("player", "color", k)
	save.save(SAVE_PATH)

func setting(key: String, fallback):
	return save.get_value("settings", key, fallback)

func set_setting(key: String, value) -> void:
	save.set_value("settings", key, value)
	save.save(SAVE_PATH)

# ---------- helpers ----------
func toast(text: String, seconds := 3.0) -> void:
	message.emit(text, seconds)

func goal(id: String) -> void:
	if goals_done.has(id): return
	goals_done[id] = true
	goal_done.emit(id)

func tune(k: String) -> float:
	return (VR_TUNE if xr_active else DESK_TUNE)[k]

func room_of(p: Vector3) -> String:
	for r in ROOMS:
		if p.x >= r[1] and p.x < r[2] and p.z >= r[3] and p.z < r[4]: return r[0]
	return "porch" if p.z >= 0.0 and p.z < 1.6 and p.x > 3.0 and p.x < 6.2 else "outside"

func space() -> PhysicsDirectSpaceState3D:
	return game.get_world_3d().direct_space_state

## Sweep a ball from a to b. Returns {} when nothing is in the way, else the hit: point, normal, fraction, collider.
func sweep(a: Vector3, b: Vector3, r: float, mask := WORLD_MASK, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis(), a)
	q.motion = b - a
	q.collision_mask = mask
	q.exclude = exclude
	var f := space().cast_motion(q)
	if f.size() < 2 or f[1] >= 1.0: return {}
	var center: Vector3 = a + (b - a) * f[1]
	q.transform = Transform3D(Basis(), center)
	q.motion = Vector3.ZERO
	var info := space().get_rest_info(q)
	if info.is_empty(): return {}
	# The reported normal can point either way on two-sided floors, so take the direction from the
	# contact back to the ball's centre, which always points out of the surface toward the ball.
	var n: Vector3 = center - info.point
	if n.length() < 0.0000001: n = a - b
	n = n.normalized()
	if n.dot(a - b) < -0.2 and (info.normal as Vector3).dot(a - b) > 0.0: n = info.normal
	return {"point": info.point, "normal": n, "fraction": f[0], "collider": instance_from_id(info.collider_id), "velocity": info.linear_velocity, "rid": info.rid}

## Deepest overlap of a ball at p: {} when free, else normal, depth, collider, velocity.
func overlap(p: Vector3, r: float, mask := WORLD_MASK, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis(), p)
	q.collision_mask = mask
	q.exclude = exclude
	var info := space().get_rest_info(q)
	if info.is_empty(): return {}
	var d: Vector3 = p - info.point
	var dist := d.length()
	var n: Vector3 = info.normal if dist < 0.00001 else d / dist
	if n.dot(info.normal) < 0.0 and dist > 0.00001: n = info.normal
	return {"normal": n, "depth": r - dist, "point": info.point, "collider": instance_from_id(info.collider_id), "velocity": info.linear_velocity}

func ray(a: Vector3, b: Vector3, mask := WORLD_MASK, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask, exclude)
	q.hit_back_faces = true
	return space().intersect_ray(q)

## Loose props within r of p (pickups on layer 2).
func props_near(p: Vector3, r: float) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis(), p)
	q.collision_mask = L_LOOSE
	var out: Array = []
	for hit in space().intersect_shape(q, 16):
		if hit.collider and not out.has(hit.collider): out.append(hit.collider)
	return out

# ---------- sounds, made on the fly so the game needs no sound files ----------
var _sounds := {}
var _players: Array = []

func _wave(kind: String) -> AudioStreamWAV:
	if _sounds.has(kind): return _sounds[kind]
	var rate := 22050
	var dur: float = {"squeak": 0.12, "thump": 0.25, "pop": 0.18, "zip": 0.3, "click": 0.05, "boing": 0.35, "chime": 0.6, "meow": 0.5}.get(kind, 0.2)
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		var k := t / dur
		var v := 0.0
		match kind:
			"squeak": ph += TAU * (1400.0 + 900.0 * sin(k * PI)) / rate; v = sin(ph) * (1.0 - k) * 0.5
			"thump": ph += TAU * (70.0 - 30.0 * k) / rate; v = sin(ph) * exp(-k * 6.0) * 0.9
			"pop": ph += TAU * (500.0 + 1500.0 * k) / rate; v = sin(ph) * exp(-k * 5.0) * 0.6
			"zip": ph += TAU * (300.0 + 2400.0 * k) / rate; v = (fmod(ph, TAU) / TAU - 0.5) * (1.0 - k) * 0.4
			"click": v = (randf() - 0.5) * exp(-k * 20.0)
			"boing": ph += TAU * (220.0 + 80.0 * sin(k * 40.0)) / rate; v = sin(ph) * (1.0 - k) * 0.5
			"chime": ph += TAU * (880.0 if k < 0.33 else (1108.0 if k < 0.66 else 1318.0)) / rate; v = sin(ph) * 0.35 * (1.0 - fmod(k * 3.0, 1.0))
			"meow": ph += TAU * (500.0 + 300.0 * sin(k * PI)) / rate; v = (sin(ph) + 0.3 * sin(ph * 2.0)) * sin(k * PI) * 0.4
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_sounds[kind] = w
	return w

func sfx(kind: String, at: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if not is_instance_valid(game): return
	var p: AudioStreamPlayer3D = null
	for a in _players:
		if not a.playing: p = a; break
	if p == null:
		if _players.size() >= 12: p = _players[0]
		else:
			p = AudioStreamPlayer3D.new()
			p.unit_size = 0.4
			p.max_distance = 12.0
			game.add_child(p)
			_players.append(p)
	p.stream = _wave(kind)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.global_position = at
	p.play()

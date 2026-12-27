## Starts everything: VR or desktop, the house, the characters, every system and the menu.
extends Node3D

const Player := preload("res://Game/player.gd")
var characters: Node3D          # the townspeople and monster figures, kept hidden as a library
var started := false

func _ready() -> void:
	G.game = self
	_start_xr()
	var house: Node3D = load("res://HouseLou/House.tscn").instantiate()
	house.autoplay = true
	house.preview_camera_when_standalone = false
	add_child(house)
	G.map = house
	if not house.loaded: await house.map_ready
	characters = (load("res://Characters/Characters.glb") as PackedScene).instantiate()
	characters.visible = false
	add_child(characters)
	_tune_for_headset()
	for path in ["res://Game/doors.gd", "res://Game/lou.gd", "res://Game/toys.gd", "res://Game/town.gd", "res://Game/tools.gd", "res://Game/kid.gd", "res://Game/capsules.gd", "res://Game/ui.gd", "res://Game/net.gd"]:
		var n: Node = load(path).new()
		n.name = path.get_file().get_basename().capitalize()
		add_child(n)
	var p := Player.new()
	p.name = "Player"
	add_child(p)
	G.ui.open_menu()

## Called by the menu.
func begin(online_room := "") -> void:
	started = true
	G.player.set_color(G.color)
	G.player.respawn()
	if G.town: G.town.arrange_team()
	if online_room != "" and G.net: G.net.join(online_room)
	if G.xr_active:
		G.toast("Reach down, put your hands on the floor and push to move. Swing and let go to fling yourself. Get your team out of the house!", 7.0)
	else:
		G.toast("Get your team out of the house! Start by the police station in Snap City.", 5.0)

func _start_xr() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		get_viewport().use_xr = true
		G.xr_active = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var rates: Array = xr.get_available_display_refresh_rates() if xr.has_method("get_available_display_refresh_rates") else []
		if rates.has(90.0): xr.display_refresh_rate = 90.0
		Engine.physics_ticks_per_second = 90
		if OS.has_feature("android"): get_viewport().msaa_3d = Viewport.MSAA_2X

func _tune_for_headset() -> void:
	var mobile := OS.has_feature("android") or OS.has_feature("mobile")
	for l in G.map.find_children("*", "DirectionalLight3D", false, false):
		(l as DirectionalLight3D).shadow_enabled = not mobile
		(l as DirectionalLight3D).directional_shadow_max_distance = 6.0
	# small props stop drawing further away, which saves a lot of draw calls on the Quest
	for body in G.map.items.values():
		var size: Vector3 = body.get_meta("dimensions", Vector3.ONE)
		var reach: float = clampf(size.length() * 40.0, 1.2, 6.0)
		for m in (body as Node).find_children("*", "MeshInstance3D", true, false):
			(m as GeometryInstance3D).visibility_range_end = reach
			(m as GeometryInstance3D).visibility_range_end_margin = 0.3
			(m as GeometryInstance3D).visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

## A monster figure for a colour: the matching figure, tinted for the unlockable ones. Stands on its base.
func make_body(color: String) -> Node3D:
	var def: Array = G.MONSTERS.get(color, G.MONSTERS["green"])
	var src := characters.find_child(String(def[2]).replace(" ", "_"), true, false) if characters else null
	if src == null and characters: src = characters.find_child(String(def[2]), true, false)
	var holder := Node3D.new()
	if src:
		var copy: Node3D = src.duplicate()
		copy.visible = true
		copy.transform.origin = Vector3.ZERO
		holder.add_child(copy)
		if def[3]:
			var m := StandardMaterial3D.new()
			m.albedo_color = def[0]
			m.roughness = 0.35
			for mi in copy.find_children("*", "MeshInstance3D", true, false) + ([copy] if copy is MeshInstance3D else []):
				(mi as MeshInstance3D).material_override = m
	else:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.014
		cap.height = 0.05
		mi.mesh = cap
		mi.position.y = 0.025
		var m := StandardMaterial3D.new()
		m.albedo_color = def[0]
		mi.material_override = m
		holder.add_child(mi)
	return holder

func townsperson(name_: String) -> Node3D:
	var src := characters.find_child(name_, true, false) if characters else null
	if src == null: return null
	var copy: Node3D = src.duplicate()
	copy.visible = true
	copy.transform.origin = Vector3.ZERO
	return copy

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
		Engine.physics_ticks_per_second = 90

# ---------------------------------------------------------------- graphics
## Ultra is the sharpest the Quest 3 can show: eye buffers above the panel's own resolution, no
## blurry edges, 4x anti-aliasing, sun shadows and full detail at every distance, at 72 Hz so the
## headset has the most time for each frame. High is a little lighter. Balanced is close to the
## first builds' look, at 90 Hz, for when things stutter.
const GRAPHICS := {
	"ultra": {"name": "Ultra", "res": 1.4, "foveation": 0, "dynamic": false, "msaa": Viewport.MSAA_4X, "shadows": true, "lod": 0.4, "hz": 72.0, "prop_range": 0.0},
	"high": {"name": "High", "res": 1.2, "foveation": 1, "dynamic": false, "msaa": Viewport.MSAA_4X, "shadows": true, "lod": 1.0, "hz": 72.0, "prop_range": 0.0},
	"balanced": {"name": "Balanced", "res": 1.0, "foveation": 2, "dynamic": true, "msaa": Viewport.MSAA_2X, "shadows": false, "lod": 2.0, "hz": 90.0, "prop_range": 5.0},
}
const GRAPHICS_ORDER := ["ultra", "high", "balanced"]
var graphics := "ultra"
var _fps_frames := 0
var _fps_since := 0
var _fps_checks := 0

func apply_graphics(level: String, chosen := false) -> void:
	if not GRAPHICS.has(level): level = "ultra"
	graphics = level
	if chosen:
		G.set_setting("graphics", level)
		G.set_setting("graphics_chosen", true)
	var q: Dictionary = GRAPHICS[level]
	var mobile := OS.has_feature("android") or OS.has_feature("mobile")
	var vp := get_viewport()
	vp.msaa_3d = q.msaa if mobile or G.xr_active else Viewport.MSAA_4X
	vp.mesh_lod_threshold = q.lod
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_16X if level != "balanced" else Viewport.ANISOTROPY_4X
	var xr := XRServer.find_interface("OpenXR")
	if G.xr_active and xr:
		xr.render_target_size_multiplier = q.res
		xr.foveation_level = q.foveation
		xr.foveation_dynamic = q.dynamic
		var rates: Array = xr.get_available_display_refresh_rates()
		var hz: float = q.hz
		if not rates.has(hz) and rates.has(90.0): hz = 90.0
		if rates.has(hz): xr.display_refresh_rate = hz
	if not G.map: return
	var shadows: bool = q.shadows or not mobile
	RenderingServer.directional_shadow_atlas_set_size(4096 if not mobile else (2048 if shadows else 1024), true)
	for l in G.map.find_children("*", "DirectionalLight3D", false, false):
		var sun := l as DirectionalLight3D
		sun.shadow_enabled = shadows
		# the house is only 13 m across; a short shadow range keeps them sharp around tiny monsters
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 4.0 if mobile else 8.0
		sun.directional_shadow_split_1 = 0.12
		sun.shadow_blur = 1.5
	# small props drew only up close before; now they draw at any distance unless Balanced is picked
	var far: float = q.prop_range
	for body in G.map.items.values():
		var size: Vector3 = body.get_meta("dimensions", Vector3.ONE)
		var reach: float = 0.0 if far <= 0.0 else clampf(size.length() * 120.0, 3.0, 12.0)
		for m in (body as Node).find_children("*", "MeshInstance3D", true, false):
			(m as GeometryInstance3D).visibility_range_end = reach
			(m as GeometryInstance3D).visibility_range_end_margin = 0.5 if reach > 0.0 else 0.0
			(m as GeometryInstance3D).visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

func _tune_for_headset() -> void:
	apply_graphics(String(G.setting("graphics", "ultra")))

## If the headset can't keep up with the picked level (frames drop well under the refresh rate for a
## few seconds), step down once to keep it smooth. A level picked by hand in the menu is left alone.
func _process(_dt: float) -> void:
	if not G.xr_active or not started or G.setting("graphics_chosen", false) or _fps_checks >= 2: return
	var now := Time.get_ticks_msec()
	if _fps_since == 0:
		_fps_since = now + 6000      # let loading hitches settle first
		_fps_frames = 0
		return
	if now < _fps_since:
		_fps_frames = 0
		return
	_fps_frames += 1
	var span := now - _fps_since
	if span < 5000: return
	var fps := _fps_frames * 1000.0 / span
	var xr := XRServer.find_interface("OpenXR")
	var target: float = xr.display_refresh_rate if xr and xr.display_refresh_rate > 0.0 else 72.0
	_fps_since = now
	_fps_frames = 0
	if fps < target * 0.8:
		var i := GRAPHICS_ORDER.find(graphics)
		if i >= 0 and i < GRAPHICS_ORDER.size() - 1:
			var lower: String = GRAPHICS_ORDER[i + 1]
			apply_graphics(lower)
			G.set_setting("graphics", lower)
			G.toast("Graphics set to %s to keep it smooth (%d fps). Change it in the menu." % [GRAPHICS[lower].name, roundi(fps)], 5.0)
			_fps_since = now + 4000
		_fps_checks += 1
	else:
		_fps_checks = 2              # it's keeping up: stop checking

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

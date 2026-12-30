## Menu, goals, messages, caught and escaped screens. On a computer it's drawn on the screen; in the
## headset the goals sit on your left wrist, messages float in front of you, and the menu is a panel
## you point at with your right hand and click with the trigger.
extends Node

const GOALS := [
	["robber", "Catch the robber in Snap City"],
	["reel", "Get the grappling reel from the police station"],
	["ladder", "Borrow the builder's ladder"],
	["parachute", "Borrow the pilot's parachute"],
	["trade", "Trade something lost under a bed at the shop"],
	["flashlight", "Find the flashlight"],
	["band", "Get a rubber band from the sketchbooks"],
	["capsule", "Open a toy capsule"],
	["out", "Get out of the bedroom"],
	["front_door", "Open the front door"],
	["porch", "Reach the porch"],
]
const BONUS := {"train": "Ride the North Line train", "pet_lou": "Pet Lou the cat", "crane": "Ride the crane", "band_fling": "Fling yourself with a rubber band"}

var menu_open := false
var hud: Control
var menu: Control
var goals_label: RichTextLabel
var status_label: Label
var toast_label: Label
var center_label: Label
var toast_until := 0.0
var won := false
var start_time := 0.0
# VR
var wrist_vp: SubViewport
var menu_vp: SubViewport
var wrist_quad: MeshInstance3D
var menu_quad: MeshInstance3D
var toast3d: Label3D
var pointer: MeshInstance3D
var pointer_down := false

func _ready() -> void:
	G.ui = self
	G.message.connect(_on_message)
	G.goal_done.connect(_on_goal)
	hud = _build_hud()
	menu = _build_menu()
	if G.xr_active:
		wrist_vp = _viewport(hud, Vector2i(560, 640))
		menu_vp = _viewport(menu, Vector2i(900, 860))
		_attach_vr.call_deferred()
	else:
		var layer := CanvasLayer.new()
		add_child(layer)
		layer.add_child(hud)
		layer.add_child(menu)

func _viewport(c: Control, size: Vector2i) -> SubViewport:
	# drawn at twice the size and shown on the same quad, so text stays crisp in the headset
	var vp := SubViewport.new()
	vp.size = size * 2
	vp.size_2d_override = size
	vp.size_2d_override_stretch = true
	vp.transparent_bg = true
	vp.gui_embed_subwindows = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	vp.add_child(c)
	return vp

func _quad(vp: SubViewport, width: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(width, width * vp.size.y / vp.size.x)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = vp.get_texture()
	m.no_depth_test = true
	m.render_priority = 10
	mi.material_override = m
	return mi

func _attach_vr() -> void:
	var p = G.player
	if p == null or p.controllers.size() < 2:
		_attach_vr.call_deferred()
		return
	wrist_quad = _quad(wrist_vp, 0.022)
	p.controllers[0].add_child(wrist_quad)
	wrist_quad.position = Vector3(0.0, 0.004, 0.012)
	wrist_quad.rotation = Vector3(deg_to_rad(-70.0), 0, 0)
	menu_quad = _quad(menu_vp, 0.09)
	G.game.add_child(menu_quad)
	toast3d = Label3D.new()
	toast3d.pixel_size = 0.00008
	toast3d.font_size = 40
	toast3d.outline_size = 10
	toast3d.width = 1100.0
	toast3d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast3d.no_depth_test = true
	toast3d.position = Vector3(0, -0.018, -0.1)
	p.xr_camera.add_child(toast3d)
	pointer = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0003
	cyl.bottom_radius = 0.0003
	cyl.height = 1.0
	pointer.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pointer.material_override = m
	G.game.add_child(pointer)
	_place_menu()

func _place_menu() -> void:
	if not menu_quad or not G.player: return
	var f: Vector3 = G.player.look_dir()
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var at: Vector3 = G.player.pos + f * 0.11 + Vector3.UP * 0.005
	menu_quad.global_transform = Transform3D(Basis.looking_at(-f, Vector3.UP), at)

# ---------------------------------------------------------------- building the HUD and menu
func _label(text: String, size := 22, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	return l

func _build_hud() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.11, 0.13, 0.78)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if G.xr_active:
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	else:
		panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		panel.position = Vector2(-380, 16)
		panel.custom_minimum_size = Vector2(360, 0)
	root.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	status_label = _label("", 18, Color("9fe7ff"))
	box.add_child(status_label)
	goals_label = RichTextLabel.new()
	goals_label.bbcode_enabled = true
	goals_label.fit_content = true
	goals_label.scroll_active = false
	goals_label.custom_minimum_size = Vector2(330, 0)
	goals_label.add_theme_font_size_override("normal_font_size", 19)
	goals_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(goals_label)
	if not G.xr_active:
		toast_label = _label("", 24, Color("ffe08a"))
		toast_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		toast_label.position = Vector2(20, 16)
		toast_label.custom_minimum_size = Vector2(700, 0)
		toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(toast_label)
		center_label = _label("", 34)
		center_label.set_anchors_preset(Control.PRESET_CENTER)
		center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center_label.position = Vector2(-450, -60)
		center_label.custom_minimum_size = Vector2(900, 0)
		center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(center_label)
		var help := _label("W crawl · mouse look · hold left or right click and drag to move a hand · Space hop · G grab · F use · P play dead · T talk · C camera · Esc menu", 15, Color(1, 1, 1, 0.8))
		help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		help.position = Vector2(16, -34)
		root.add_child(help)
		var dot := _label("·", 30)
		dot.set_anchors_preset(Control.PRESET_CENTER)
		dot.position = Vector2(-4, -22)
		root.add_child(dot)
	else:
		center_label = _label("", 24)
		center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(center_label)
	_refresh_goals()
	return root

func _button(text: String, cb: Callable, size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, 58)
	b.pressed.connect(cb)
	return b

func _build_menu() -> Control:
	var root := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.2, 0.24, 0.96)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	root.add_theme_stylebox_override("panel", sb)
	if G.xr_active: root.set_anchors_preset(Control.PRESET_FULL_RECT)
	else:
		root.set_anchors_preset(Control.PRESET_CENTER)
		root.custom_minimum_size = Vector2(820, 0)
		root.position = Vector2(-410, -330)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	root.add_child(box)
	box.add_child(_label("Finger Monsters", 46, Color("76ec25")))
	box.add_child(_label("Escape the house. Pick your monster:", 22))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.name = "Monsters"
	box.add_child(grid)
	box.add_child(_button("Play solo", func(): _start("")))
	box.add_child(_label("Play together (everyone picks the same room):", 20))
	var rooms := HBoxContainer.new()
	for r in ["Room A", "Room B", "Room C"]:
		var b := _button(r, func(): _start(r.replace(" ", "-").to_lower()), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rooms.add_child(b)
	box.add_child(rooms)
	var opts := HBoxContainer.new()
	var smooth := CheckBox.new()
	smooth.text = "Smooth turning"
	smooth.button_pressed = G.setting("smooth_turn", false)
	smooth.toggled.connect(func(on): G.set_setting("smooth_turn", on))
	smooth.add_theme_font_size_override("font_size", 20)
	opts.add_child(smooth)
	var mic := CheckBox.new()
	mic.text = "Open mic (no button to talk)"
	mic.button_pressed = G.setting("open_mic", false)
	mic.toggled.connect(func(on): G.set_setting("open_mic", on))
	mic.add_theme_font_size_override("font_size", 20)
	opts.add_child(mic)
	box.add_child(opts)
	var gfx := HBoxContainer.new()
	gfx.name = "Graphics"
	gfx.add_theme_constant_override("separation", 10)
	box.add_child(gfx)
	if not G.xr_active:
		var srv := HBoxContainer.new()
		srv.add_child(_label("Co-op server:", 18))
		var line := LineEdit.new()
		line.text = G.setting("server", "wss://finger-monsters.onrender.com")
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.text_changed.connect(func(t): G.set_setting("server", t.strip_edges()))
		srv.add_child(line)
		box.add_child(srv)
		box.add_child(_button("Quit", func(): get_tree().quit(), 20))
	return root

func _fill_graphics() -> void:
	var row := menu.find_child("Graphics", true, false) as HBoxContainer
	if row == null: return
	for c in row.get_children(): c.queue_free()
	row.add_child(_label("Graphics:", 20))
	for k in G.game.GRAPHICS_ORDER:
		var b := _button(G.game.GRAPHICS[k].name, func(): G.game.apply_graphics(k, true); _fill_graphics(), 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := StyleBoxFlat.new()
		st.bg_color = Color("76ec25") if k == G.game.graphics else Color(0.16, 0.34, 0.38)
		st.set_corner_radius_all(12)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_color_override("font_color", Color.BLACK if k == G.game.graphics else Color.WHITE)
		row.add_child(b)

func _fill_monsters() -> void:
	var grid := menu.find_child("Monsters", true, false) as GridContainer
	for c in grid.get_children(): c.queue_free()
	var have := G.unlocked()
	for k in G.MONSTERS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(140, 64)
		b.add_theme_font_size_override("font_size", 16)
		var def: Array = G.MONSTERS[k]
		if have.has(k):
			b.text = def[1]
			var st := StyleBoxFlat.new()
			st.bg_color = (def[0] as Color).darkened(0.15 if k != G.color else 0.0)
			st.set_corner_radius_all(12)
			st.border_color = Color.WHITE
			st.set_border_width_all(4 if k == G.color else 0)
			b.add_theme_stylebox_override("normal", st)
			b.add_theme_stylebox_override("hover", st)
			b.add_theme_color_override("font_color", Color.BLACK)
			b.pressed.connect(func(): G.set_color(k); _fill_monsters())
		else:
			b.text = "?"
			b.disabled = true
		grid.add_child(b)

func open_menu() -> void:
	menu_open = true
	_fill_monsters()
	_fill_graphics()
	menu.visible = true
	if menu_quad:
		menu_quad.visible = true
		_place_menu()
	if G.player: G.player.state = "menu" if not G.game.started else G.player.state
	if not G.xr_active: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_menu() -> void:
	menu_open = false
	menu.visible = false
	if menu_quad: menu_quad.visible = false
	if pointer: pointer.visible = false

func toggle_menu() -> void:
	if menu_open and G.game.started: close_menu()
	else: open_menu()

func _start(room: String) -> void:
	close_menu()
	start_time = G.time
	if G.player.state == "menu": G.player.state = "play"
	if not G.game.started: G.game.begin(room)
	elif room != "" and G.net: G.net.join(room)
	if not G.xr_active: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu") and not G.xr_active:
		if menu_open and G.game.started:
			close_menu()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else: open_menu()

# ---------------------------------------------------------------- messages and goals
func _on_message(text: String, seconds: float) -> void:
	toast_until = G.time + seconds
	if toast_label: toast_label.text = text
	if toast3d: toast3d.text = text

func _on_goal(id: String) -> void:
	_refresh_goals()
	var name_ := ""
	for g in GOALS:
		if g[0] == id: name_ = g[1]
	if BONUS.has(id): name_ = BONUS[id]
	if name_ != "": G.sfx("chime", G.player.pos if G.player else Vector3.ZERO, -8.0)
	if id == "porch": _win()

func _refresh_goals() -> void:
	if not goals_label: return
	var done := 0
	var t := ""
	for g in GOALS:
		var ok: bool = G.goals_done.has(g[0])
		if ok: done += 1
		t += ("[color=#76ec25]✔ %s[/color]\n" if ok else "☐ %s\n") % g[1]
	for k in BONUS:
		if G.goals_done.has(k): t += "[color=#ffd166]★ %s[/color]\n" % BONUS[k]
	goals_label.text = "[b]Goals %d/%d[/b]\n%s" % [done, GOALS.size(), t]

func _win() -> void:
	if won: return
	won = true
	var secs := int(G.time - start_time)
	G.toast("You escaped the house in %d:%02d! Keep exploring, or open the menu to play again." % [secs / 60, secs % 60], 10.0)
	G.sfx("chime", G.player.pos, 0.0)
	if G.net: G.net.event("escaped")

func _process(_dt: float) -> void:
	var p = G.player
	if p == null: return
	if toast_label and G.time > toast_until: toast_label.text = ""
	if toast3d: toast3d.visible = G.time <= toast_until
	var room := G.room_of(p.pos)
	if G.game.started:
		if room != "Snap City bedroom" and room != "": G.goal("out")
		if room == "porch": G.goal("porch")
	var secs := int(G.time - start_time) if G.game.started else 0
	status_label.text = "%s · %d:%02d%s" % [room.capitalize(), secs / 60, secs % 60, ("  · co-op %s" % G.net.status()) if G.net and G.net.status() != "" else ""]
	var c := ""
	if p.state == "caught": c = "Caught! A teammate can free you by touching the rescue jar.\nPress A (R on a computer) to go back to the start."
	elif p.playing_dead: c = "Playing dead…"
	if center_label: center_label.text = c
	if G.xr_active and menu_open and menu_quad and pointer: _point_at_menu()

func _point_at_menu() -> void:
	var p = G.player
	var h = p.hands[1]
	var from: Vector3 = h.pos
	var dir: Vector3 = G.tools.aim_of(h) if G.tools else p.look_dir()
	var plane := Plane(menu_quad.global_basis.z, menu_quad.global_position)
	var hit = plane.intersects_ray(from, dir)
	if hit == null:
		pointer.visible = false
		return
	var local: Vector3 = menu_quad.global_transform.affine_inverse() * hit
	var size: Vector2 = (menu_quad.mesh as QuadMesh).size
	var uv := Vector2(local.x / size.x + 0.5, 0.5 - local.y / size.y)
	var on := uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0
	G.tools._stretch(pointer, from, hit if on else from + dir * 0.15)
	if not on: return
	var px := Vector2(uv.x * menu_vp.size.x, uv.y * menu_vp.size.y)
	var mm := InputEventMouseMotion.new()
	mm.position = px
	mm.global_position = px
	menu_vp.push_input(mm)
	var down: bool = h.trigger > 0.6
	if down != pointer_down:
		pointer_down = down
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = down
		mb.position = px
		mb.global_position = px
		menu_vp.push_input(mb)

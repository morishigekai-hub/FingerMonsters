## Boots the real game headless (desktop mode), starts a solo run and checks the basics.
## godot --headless --path . --script tests/boot_test.gd
extends SceneTree
var frames := 0
var game: Node
func _initialize():
	game = load("res://Game/Main.tscn").instantiate()
	root.add_child(game)
func _process(_dt):
	frames += 1
	if frames == 5:
		var g = root.get_node("G")
		print("BOOT map loaded=", g.map != null and g.map.loaded, " player=", g.player != null, " systems=", [g.doors != null, g.lou != null, g.toys != null, g.town != null, g.tools != null, g.kid != null, g.capsules != null, g.ui != null, g.net != null])
		game.begin("")
		g.ui.close_menu()
	if frames == 200:
		var g = root.get_node("G")
		print("AFTER 200 frames pos=", g.player.pos, " grounded=", g.player.grounded, " state=", g.player.state)
		quit()
	return false

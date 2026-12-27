## Joins a room on a local relay (server/server.js on port 18081) and checks the round trip.
extends SceneTree
var G
func _initialize():
	root.add_child(load("res://Game/Main.tscn").instantiate())
	call_deferred("run")
func run():
	for i in 3: await physics_frame
	G = root.get_node("G")
	G.save.set_value("settings", "server", "ws://127.0.0.1:18081")
	G.game.begin("test")
	G.ui.close_menu()
	for i in 240: await physics_frame
	print("NET connected=", G.net.connected, " id=", G.net.my_id, " host=", G.net.host_id, " peers=", G.net.peers.size(), " status=", G.net.status())
	if G.net.peers.size() > 0:
		var p = G.net.peers.values()[0]
		print("NET peer colour=", p.color, " at ", p.pos, " body in tree=", p.body.is_inside_tree())
	print("NET teammates now: ", G.town.teammates.keys())
	quit()

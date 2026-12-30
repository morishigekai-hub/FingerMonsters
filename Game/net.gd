## Co-op: a WebSocket connection to the small relay server in server/, shared by everyone in the
## same room. Sends where you and your hands are, the doors, the kid (from whoever got there first),
## and proximity voice: you hear teammates from where they are, louder when close.
extends Node

const VOICE_RATE := 16000
var ws := WebSocketPeer.new()
var room := ""
var my_id := -1
var host_id := -1
var connected := false
var peers := {}            # id -> {color, body, hands, voice, playback, pos, hpos, yaw, dead, caught, radio}
var radio := false
var talking := false
var send_t := 0.0
var kid_t := 0.0
var retry_t := 0.0
var mic: AudioStreamPlayer
var capture: AudioEffectCapture
var voice_buf := PackedByteArray()

func _ready() -> void:
	G.net = self

func status() -> String:
	if room == "": return ""
	return ("%s · %d here" % [room, peers.size() + 1]) if connected else "connecting…"

func is_host() -> bool:
	return room == "" or not connected or host_id == my_id

func color_taken(k: String) -> bool:
	for p in peers.values():
		if p.color == k: return true
	return false

func join(r: String) -> void:
	room = r
	_connect()
	_setup_mic()

func _connect() -> void:
	var base := String(G.setting("server", "wss://finger-monsters.onrender.com")).trim_suffix("/")
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 20
	ws.connect_to_url("%s/?room=%s" % [base, room.uri_encode()])
	connected = false

func _send(d: Dictionary) -> void:
	if connected: ws.send_text(JSON.stringify(d))

# ---------------------------------------------------------------- outgoing
func set_talking(on: bool) -> void:
	talking = on

func held_changed(_hand: int, _body) -> void:
	pass

func door_changed(key: String, a: float) -> void:
	_send({"t": "door", "key": key, "a": a})

func event(e: String) -> void:
	_send({"t": "ev", "e": e, "c": G.color})

func kid_state(k) -> void:
	if not connected or not is_host(): return
	kid_t -= get_physics_process_delta_time()
	if kid_t > 0.0: return
	kid_t = 0.1
	_send({"t": "kid", "x": k.at.x, "z": k.at.z, "yaw": k.yaw, "head": k.head_yaw, "walk": k.walk, "reach": k.reach, "phase": k.phase, "visible": k.visible, "room": k.room})

func _send_state() -> void:
	var p = G.player
	var hs: Array = []
	for h in p.hands: hs.append_array([snappedf(h.pos.x, 0.0001), snappedf(h.pos.y, 0.0001), snappedf(h.pos.z, 0.0001)])
	_send({"t": "s", "p": [snappedf(p.pos.x, 0.0001), snappedf(p.pos.y, 0.0001), snappedf(p.pos.z, 0.0001)], "h": hs, "y": snappedf(p._yaw_basis().get_euler().y, 0.01),
		"c": G.color, "d": 1 if p.playing_dead else 0, "k": 1 if p.state == "caught" else 0, "r": 1 if radio else 0})

# ---------------------------------------------------------------- incoming
func _on_json(d) -> void:
	if typeof(d) != TYPE_DICTIONARY: return
	match String(d.get("t", "")):
		"welcome":
			my_id = int(d.id)
			host_id = int(d.host)
		"host": host_id = int(d.id)
		"bye": _drop_peer(int(d.id))
		"s": _peer_state(int(d.id), d)
		"kid":
			if G.kid and not is_host(): G.kid.apply_net(d)
		"door":
			var key := String(d.get("key", ""))
			if G.doors and G.doors.doors.has(key): G.map.set_door_open(G.doors.doors[key].body, float(d.get("a", 1.0)) > 0.5)
		"free":
			if int(d.get("to", -1)) == my_id and G.player: G.player.free_from_jar()
		"ev":
			var who: String = G.MONSTERS.get(String(d.get("c", "")), ["", "A teammate"])[1]
			match String(d.e):
				"robber":
					if G.town: G.town.catch_robber()
				"caught": G.toast("%s got caught! Touch the rescue jar to free them." % who, 4.0)
				"escaped": G.toast("%s escaped the house!" % who, 4.0)
				"capsule": G.toast("%s opened a toy capsule." % who, 3.0)

func _peer_state(id: int, d: Dictionary) -> void:
	if id == my_id: return
	if not peers.has(id):
		var color := String(d.get("c", "green"))
		var body: Node3D = G.game.make_body(color)
		G.game.add_child(body)
		var hands: Array = []
		for i in 2:
			var mh := MonsterHand.new()
			G.game.add_child(mh)
			mh.setup(i == 0, G.MONSTERS.get(color, G.MONSTERS["green"])[0], true)
			mh.upper_len = 0.026
			mh.lower_len = 0.025
			mh.hand_scale = 0.9
			hands.append(mh)
		var voice := AudioStreamPlayer3D.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = VOICE_RATE
		gen.buffer_length = 0.6
		voice.stream = gen
		voice.unit_size = 0.3
		voice.max_distance = 6.0
		G.game.add_child(voice)
		voice.play()
		peers[id] = {"color": color, "body": body, "hands": hands, "voice": voice, "playback": voice.get_stream_playback(), "pos": Vector3.ZERO, "hpos": [Vector3.ZERO, Vector3.ZERO], "yaw": 0.0}
		if G.town: G.town.remove_teammate(color)
		G.toast("%s joined!" % G.MONSTERS.get(color, ["", "A monster"])[1], 3.0)
	var p: Dictionary = peers[id]
	var pp: Array = d.get("p", [0, 0, 0])
	p.pos = Vector3(pp[0], pp[1], pp[2])
	var hh: Array = d.get("h", [])
	if hh.size() == 6: p.hpos = [Vector3(hh[0], hh[1], hh[2]), Vector3(hh[3], hh[4], hh[5])]
	p.yaw = float(d.get("y", 0.0))
	p.dead = int(d.get("d", 0)) == 1
	p.caught = int(d.get("k", 0)) == 1
	p.radio = int(d.get("r", 0)) == 1

func _drop_peer(id: int) -> void:
	if not peers.has(id): return
	var p: Dictionary = peers[id]
	p.body.queue_free()
	for h in p.hands: h.queue_free()
	p.voice.queue_free()
	peers.erase(id)
	if G.town: G.town.arrange_team()

# ---------------------------------------------------------------- voice
func _setup_mic() -> void:
	if mic: return
	if OS.has_feature("android"): OS.request_permissions()
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "Mic")
	AudioServer.set_bus_mute(bus, true)
	capture = AudioEffectCapture.new()
	capture.buffer_length = 0.5
	AudioServer.add_bus_effect(bus, capture)
	mic = AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = "Mic"
	add_child(mic)
	mic.play()

func _ulaw(x: float) -> int:
	var v := minf(absf(x) * 1.6, 1.0)
	return (0x80 if x < 0.0 else 0) | int(log(1.0 + 255.0 * v) / log(256.0) * 127.0)

func _unulaw(b: int) -> float:
	var m := float(b & 0x7F) / 127.0
	return (-1.0 if b & 0x80 else 1.0) * (pow(256.0, m) - 1.0) / 255.0

func _send_voice() -> void:
	if capture == null: return
	var frames := capture.get_frames_available()
	if frames <= 0: return
	var buf := capture.get_buffer(frames)
	var speak: bool = talking or G.setting("open_mic", false) or (not G.xr_active and Input.is_action_pressed("talk"))
	if not speak or (G.player and G.player.playing_dead): return
	var step := maxi(1, int(round(AudioServer.get_mix_rate() / VOICE_RATE)))
	var i := 0
	while i < buf.size():
		voice_buf.append(_ulaw((buf[i].x + buf[i].y) * 0.5))
		i += step
	if voice_buf.size() >= VOICE_RATE / 25:
		var pkt := PackedByteArray([1, 1 if radio else 0])
		pkt.append_array(voice_buf)
		ws.send(pkt, WebSocketPeer.WRITE_MODE_BINARY)
		voice_buf.clear()

func _on_voice(pkt: PackedByteArray) -> void:
	if pkt.size() < 5 or pkt[0] != 1: return
	var id := pkt.decode_u16(1)
	var on_radio := pkt[3] == 1
	if not peers.has(id): return
	var p: Dictionary = peers[id]
	var pb: AudioStreamGeneratorPlayback = p.playback
	if pb == null: return
	(p.voice as AudioStreamPlayer3D).attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED if on_radio else AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	var n := mini(pkt.size() - 4, pb.get_frames_available())
	for i in n:
		var v := _unulaw(pkt[4 + i])
		pb.push_frame(Vector2(v, v))

# ---------------------------------------------------------------- loop
func _process(dt: float) -> void:
	if room == "": return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not connected:
			connected = true
			G.toast("Connected to %s. Hold the left trigger to talk." % room if G.xr_active else "Connected to %s. Hold T to talk." % room, 4.0)
		while ws.get_available_packet_count() > 0:
			var pkt := ws.get_packet()
			if ws.was_string_packet(): _on_json(JSON.parse_string(pkt.get_string_from_utf8()))
			else: _on_voice(pkt)
		send_t -= dt
		if send_t <= 0.0 and G.player:
			send_t = 1.0 / 15.0
			_send_state()
		_send_voice()
		_free_check()
	elif st == WebSocketPeer.STATE_CLOSED:
		if connected:
			connected = false
			G.toast("Lost the co-op connection. Trying again…", 3.0)
			for id in peers.keys(): _drop_peer(id)
		retry_t -= dt
		if retry_t <= 0.0:
			retry_t = 5.0
			_connect()
	for id in peers:
		var p: Dictionary = peers[id]
		var k := minf(1.0, dt * 10.0)
		var b: Node3D = p.body
		b.global_position = b.global_position.lerp(p.pos - Vector3.UP * G.BODY_R, k)
		b.rotation = Vector3(-PI / 2 if p.get("dead", false) else 0.0, p.yaw, 0.0)
		var yaw_b := Basis(Vector3.UP, p.yaw)
		if not p.has("shown"): p.shown = [p.hpos[0], p.hpos[1]]
		for i in 2:
			p.shown[i] = (p.shown[i] as Vector3).lerp(p.hpos[i], k)
			var sh: Vector3 = (p.pos as Vector3) + yaw_b * Vector3(-0.013 if i == 0 else 0.013, -0.01, -0.004)
			(p.hands[i] as MonsterHand).pose(sh, p.shown[i], yaw_b, yaw_b, 0.2, 0.0, dt)
		(p.voice as Node3D).global_position = p.pos

## Touch the rescue jar while a teammate is in it to let them out.
func _free_check() -> void:
	if not G.kid or not G.player: return
	var jar: Vector3 = G.kid.jar_point()
	for id in peers:
		if peers[id].get("caught", false):
			for h in G.player.hands:
				if h.pos.distance_to(jar) < 0.05:
					_send({"t": "free", "to": id})
					G.toast("You freed your teammate!", 2.5)
					return

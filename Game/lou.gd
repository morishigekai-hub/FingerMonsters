## Makes Lou the cat solid. Collision shapes ride on her skeleton, so as she walks her 66-second route
## she bumps you out of the way, shoves props, and you can even climb onto her back for a ride.
extends Node

var skel: Skeleton3D
var parts: Array = []      # [bone index, AnimatableBody3D, local offset]
var meow_cool := 0.0
var plow: AnimatableBody3D        # a low shape between her front legs that shoves small things out of her way

func _ready() -> void:
	G.lou = self
	if not G.map.kitty: return
	var found: Array = G.map.kitty.find_children("*", "Skeleton3D", true, false)
	if found.is_empty(): return
	skel = found[0]
	# poses update on the physics tick, so the shapes and the drawn cat stay together
	G.map.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	# body: hips to chest; head; four legs. Sizes follow her rest skeleton.
	_capsule_between("hips", "chest", 0.075)
	_capsule_between("chest", "neck1", 0.065)
	_sphere("head", 0.06)
	for leg in [["frontUpr.L", "frontLwr.L"], ["frontUpr.R", "frontLwr.R"], ["rearUpr.L", "rearLwr.L"], ["rearUpr.R", "rearLwr.R"]]:
		_capsule_between(leg[0], leg[1], 0.022)
		_capsule_between(leg[1], leg[1].replace("Lwr", "Horselink"), 0.018)
		var paw: String = leg[1].replace("Lwr", "Toe")
		_capsule_between(leg[1].replace("Lwr", "Horselink"), paw if _bone(paw) >= 0 else leg[1].replace("Lwr", "Foot"), 0.016)
	_capsule_between("tail1", "tail3", 0.018)
	var box := BoxShape3D.new()
	box.size = Vector3(0.13, 0.17, 0.06)
	plow = _body(box, Transform3D.IDENTITY)
	_update()

func _bone(n: String) -> int:
	return skel.find_bone(n) if skel else -1

func _body(shape: Shape3D, at: Transform3D) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.name = "Lou collider"
	b.collision_layer = G.L_FURNITURE
	b.collision_mask = G.L_LOOSE
	b.sync_to_physics = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = at
	b.add_child(cs)
	G.game.add_child(b)
	return b

func _capsule_between(a: String, b: String, r: float) -> void:
	var ia := _bone(a)
	var ib := _bone(b)
	if ia < 0 or ib < 0: return
	var pa := skel.get_bone_global_rest(ia).origin
	var pb := skel.get_bone_global_rest(ib).origin
	var scale := skel.global_basis.get_scale().x
	var len := pa.distance_to(pb) * scale
	if len < 0.005: return
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = maxf(len + r * 2.0, r * 2.01)
	# shape local to the bone a: aligned with the direction to b
	var rest_a := skel.get_bone_global_rest(ia)
	var dir_local := (rest_a.affine_inverse() * pb).normalized()
	var mid_local := (rest_a.affine_inverse() * ((pa + pb) * 0.5))
	var up := dir_local
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(side, up, side.cross(up)).orthonormalized()
	var body := _body(cap, Transform3D.IDENTITY)
	parts.append([ia, body, Transform3D(basis, mid_local)])

func _sphere(a: String, r: float) -> void:
	var ia := _bone(a)
	if ia < 0: return
	var s := SphereShape3D.new()
	s.radius = r
	var body := _body(s, Transform3D.IDENTITY)
	parts.append([ia, body, Transform3D(Basis(), Vector3(0, 0.03, 0.02))])

func _update() -> void:
	var sg := skel.global_transform
	var unscale := Basis().scaled(Vector3.ONE / maxf(0.0001, sg.basis.get_scale().x))
	for p in parts:
		var t: Transform3D = sg * skel.get_bone_global_pose(p[0]) * p[2]
		t.basis = (t.basis * unscale).orthonormalized()
		(p[1] as AnimatableBody3D).global_transform = t
	if plow:
		var hips := sg * skel.get_bone_global_pose(_bone("hips")).origin
		var chest := sg * skel.get_bone_global_pose(_bone("chest")).origin
		var fwd := Vector3(chest.x - hips.x, 0.0, chest.z - hips.z)
		if fwd.length() > 0.001:
			fwd = fwd.normalized()
			var base := chest.y - 0.255
			plow.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), Vector3(chest.x, base + 0.095, chest.z) + fwd * 0.03)

func _physics_process(dt: float) -> void:
	if not skel: return
	_update()
	meow_cool = maxf(0.0, meow_cool - dt)
	if meow_cool <= 0.0 and G.player:
		for h in G.player.hands:
			if h.planted and h.collider is AnimatableBody3D and String(h.collider.name) == "Lou collider":
				G.sfx("meow", h.pos, -4.0, randf_range(0.9, 1.1))
				meow_cool = 6.0
				G.goal("pet_lou")
				break

func head_position() -> Vector3:
	var i := _bone("head")
	return skel.global_transform * skel.get_bone_global_pose(i).origin if i >= 0 else Vector3.ZERO

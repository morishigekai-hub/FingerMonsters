## House 05. A map scene. It does not own any player, hands or input actions.
extends Node3D
signal map_ready
signal picked_up(item:RigidBody3D)
signal released(item:RigidBody3D)
signal spilled(item:RigidBody3D, amount:float)
const Liquid = preload("res://HouseLou/spill.gd")
const ModelLoader = preload("res://HouseLou/model_loader.gd")
const SCENERY = 1
const LOOSE = 2
const FURNITURE = 4
@export var autoplay=true
@export var preview_camera_when_standalone=true
@export var default_lighting=true
var items={}
var catalog={}
var holds={}
var origins={}
var fluids={}
var hinges={}
var residents={}
var spawns={}
var ducks={}
var anim:AnimationPlayer
var house:Node3D
var liquid
var loaded=false
var kitty:Node3D
var elapsed=0.0

## The Quest build imports a trimmed copy of the model ahead of time (tools/quest_map.mjs), which
## starts much faster on the headset and gets compressed textures. Without it, the full model is
## unpacked while the game starts, as before.
const QUEST_MODEL = "res://HouseLou/Model/House-Lou-Quest.glb"

func _ready():
 if ResourceLoader.exists(QUEST_MODEL):
  house=(load(QUEST_MODEL) as PackedScene).instantiate()
 else:
  var doc=GLTFDocument.new()
  var state=GLTFState.new()
  if ModelLoader.populate(doc,state)!=OK:
   push_error("House 05 could not load the model. Keep the Model directory with this project.")
   return
  house=doc.generate_scene(state,30.0)
 add_child(house)
 catalog=JSON.parse_string(FileAccess.get_file_as_string("res://HouseLou/items.json"))
 var meshes=house.find_children("*","MeshInstance3D",true,false)
 var by_id={}
 for n in house.find_children("*","Node3D",true,false):
  var tag=String(n.name)
  if tag.begins_with("Spawn_"):
   spawns[tag]=n
   n.add_to_group("fm_spawn")
  if tag.begins_with("Resident_"):
   residents[tag]=n
   n.add_to_group("fm_resident")
   n.set_meta("grabbable",false)
  if tag=="Lou • master":kitty=n
 for m in meshes:
  var key=String(m.name).left(6)
  if catalog.has(key):by_id[key]=m
 # Make an intact object out of its visible parts. The incoming glTF has
 # separate nodes for laces, labels and drink surfaces.
 for key in catalog:
  var def=catalog[key]
  if def.has("owner") and by_id.has(key) and by_id.has(def.owner):
   var m=by_id[key]
   if m.get_parent()!=by_id[def.owner]:m.reparent(by_id[def.owner],true)
 for key in by_id:
  var def=catalog[key]
  if def.has("owner"):continue
  _make_pickup(key,by_id[key],def)
 for m in meshes:
  if not m.mesh or _is_prop_child(m):continue
  var nm=String(m.name)
  if nm.begins_with("Water • Bedside"):
   # Water animation tracks retain their node paths while the glass is carried.
   var best=0.26
   for body in fluids:
    var d=body.global_position.distance_to(m.global_position)
    if body.get_meta("kind")=="water" and d<best:
     best=d
     fluids[body].visual=m
     fluids[body].offset=body.global_transform.affine_inverse()*m.global_transform
   continue
  if nm.begins_with("Duck •"):
   _duck(m)
   continue
  if nm.contains("• lever") and ("town" in nm or "Railway" in nm or "Jurassic" in nm or "entry" in nm or "Bathroom" in nm):
   _door(m)
   continue
  if _skip_static(m):continue
  _fixed(m)
 for key in catalog:
  if catalog[key].kind=="contents" and by_id.has(key) and items.has(catalog[key].owner):
   var body=items[catalog[key].owner]
   var surface=by_id[key]
   fluids[body].visual=surface
   fluids[body].offset=body.global_transform.affine_inverse()*surface.global_transform
 anim=house.find_children("*","AnimationPlayer",true,false)[0]
 var clip=anim.get_animation("HouseLoop")
 clip.loop_mode=Animation.LOOP_LINEAR
 if autoplay:anim.play("HouseLoop")
 liquid=Liquid.new()
 liquid.name="Spill effects"
 add_child(liquid)
 if default_lighting:_lights()
 if preview_camera_when_standalone and get_tree().current_scene==self and DisplayServer.get_name()!="headless":
  var preview=preload("res://HouseLou/tour.gd").new()
  preview.map=self
  preview.name="Preview only"
  add_child(preview)
 loaded=true
 map_ready.emit()

func _lights():
 var env=WorldEnvironment.new()
 env.environment=Environment.new()
 var e=env.environment
 e.background_mode=Environment.BG_COLOR
 e.background_color=Color("adcbde")
 e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 e.ambient_light_color=Color("fff5e5")
 e.ambient_light_energy=.75
 e.tonemap_mode=Environment.TONE_MAPPER_FILMIC
 add_child(env)
 var sun=DirectionalLight3D.new()
 sun.rotation_degrees=Vector3(-38,-34,0)
 sun.light_energy=1.37
 sun.light_color=Color("ffebca")
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=21
 add_child(sun)
 for p in [Vector3(2.15,2.19,-7.92),Vector3(6.45,2.23,-7.92),Vector3(10.75,2.23,-7.92),Vector3(2.5,2.053,-2.16),Vector3(7.66,2.05,-2.58),Vector3(11.43,2.15,-2.05),Vector3(6.45,2.22,-5)]:
  var bulb=OmniLight3D.new()
  bulb.light_color=Color("fff3d9")
  bulb.position=p
  bulb.omni_range=3.95
  bulb.light_energy=.72
  add_child(bulb)

func _is_prop_child(n):
 while n and n!=house:
  if n is RigidBody3D or String(n.name).begins_with("FM"):return true
  n=n.get_parent()
 return false

func _skip_static(m):
 var nm=String(m.name)
 if nm.begins_with("NoCol"):return true
 if kitty and kitty.is_ancestor_of(m):return true
 if nm.begins_with("Water •") or nm.begins_with("Foam •"):return true
 for prefix in ["Lettering","Ground cover","Wall print","Runner • stitched","Fern •","Water margin","Plant •","Spruce","Track bed","Stud course","Reading lights","Ceiling","Crown •","Shelf labels","Lamp pool","Bumper trim","Side seam","Sisal","Lap siding","Flowers","Roof •","Brick chimney","Standing seam","Piped upholstery","Lost marbles","Lou • cushion stitching","Pins •","Kitchen • glazed","Window • six","Bed wall •","Desk • school","Midnight","Night sky"]:
  if nm.begins_with(prefix):return true
 return false

func _fixed(m:MeshInstance3D):
 var shape=m.mesh.create_trimesh_shape()
 if not shape:return
 shape.backface_collision=true
 var body=StaticBody3D.new()
 body.collision_layer=SCENERY
 body.collision_mask=LOOSE
 var slot=CollisionShape3D.new()
 slot.shape=shape
 m.add_child(body)
 body.add_child(slot)

func _make_pickup(key,m:MeshInstance3D,def):
 var box=m.get_aabb()
 var size=box.size.abs()
 var cen=box.get_center()
 var body=RigidBody3D.new()
 body.name=key+" "+def.title
 body.set_meta("label",def.title)
 body.set_meta("id",key)
 body.set_meta("kind",def.kind)
 body.set_meta("grabbable",true)
 body.set_meta("dimensions",size)
 body.freeze=true
 body.freeze_mode=RigidBody3D.FREEZE_MODE_KINEMATIC
 body.continuous_cd=true
 body.can_sleep=true
 body.mass=clampf(size.x*size.y*size.z*165,.012,1.68)
 body.linear_damp=.24
 body.angular_damp=.72
 body.collision_layer=LOOSE
 body.collision_mask=SCENERY|LOOSE|FURNITURE
 var cs=CollisionShape3D.new()
 var material=PhysicsMaterial.new()
 material.friction=.69
 material.bounce=.035
 if def.kind=="ball":
  var sphere=SphereShape3D.new()
  sphere.radius=size.length()*.274
  cs.shape=sphere
  material.bounce=.39
 elif def.kind in ["drink","water"] or def.title in ["Soup tin","Jam jar","Spice tin","Paper roll","Cookie tin","Plate","Shampoo","Bathroom bottle","Bowl"]:
  var cyl=CylinderShape3D.new()
  cyl.height=maxf(.009,size.y*.98)
  cyl.radius=maxf(.006,minf(size.x,size.z)*.493)
  cs.shape=cyl
  if def.kind=="drink":cen.x=box.position.x+cyl.radius
 else:
  var shape=BoxShape3D.new()
  shape.size=Vector3(maxf(size.x*.958,.006),maxf(size.y*.958,.006),maxf(size.z*.958,.006))
  cs.shape=shape
  if def.kind=="cloth":
   material.friction=.93
   body.angular_damp=3.6
   body.linear_damp=1.4
 body.physics_material_override=material
 body.add_child(cs)
 add_child(body)
 body.global_transform=Transform3D(m.global_basis.orthonormalized(),m.to_global(cen))
 m.reparent(body,true)
 body.add_to_group("fm_pickup")
 items[key]=body
 origins[body]=body.transform
 if def.kind in ["drink","water"]:
  fluids[body]={"visual":null,"offset":Transform3D.IDENTITY,"level":1.0,"cooldown":0.0,"radius":minf(size.x,size.z)*.454,"height":size.y,"water":def.kind=="water"}
 return body

func _duck(m):
 # A local proxy follows the track until picked up. The animated node stays
 # in place, keeping the glTF animation paths valid for all other objects.
 var proxy=MeshInstance3D.new()
 proxy.mesh=m.mesh
 add_child(proxy)
 proxy.global_transform=m.global_transform
 m.visible=false
 var body=_make_pickup("Duck"+String(m.name).right(1),proxy,{"title":"Rubber duck","kind":"duck"})
 ducks[body]={"target":m,"offset":m.global_transform.affine_inverse()*body.global_transform,"floating":true}

func _door(m):
 var body=AnimatableBody3D.new()
 body.name="Hinge "+String(m.name)
 body.collision_layer=FURNITURE
 body.collision_mask=LOOSE
 body.sync_to_physics=false
 var shape=CollisionShape3D.new()
 var box=BoxShape3D.new()
 var bounds=m.get_aabb()
 box.size=Vector3(bounds.size.x,bounds.size.y,.054)
 shape.position=Vector3(bounds.get_center().x,bounds.get_center().y,0)
 shape.shape=box
 body.add_child(shape)
 add_child(body)
 body.global_transform=m.global_transform
 m.reparent(body,true)
 body.add_to_group("fm_door")
 hinges[body]={"open":body.rotation.y,"closed":0.0,"tween":null}

func set_door_open(door,opened:bool):
 if not hinges.has(door):return false
 var data=hinges[door]
 if data.tween:data.tween.kill()
 data.tween=create_tween().set_trans(Tween.TRANS_SINE)
 data.tween.tween_property(door,"rotation:y",data.open if opened else data.closed,.51)
 return true

func can_grab(item) -> bool:
 return is_instance_valid(item) and item is RigidBody3D and origins.has(item) and item.is_in_group("fm_pickup") and item.get_meta("grabbable",false)==true and not item.is_in_group("fm_resident")

func _unmoor(item):
 if ducks.has(item):ducks[item].floating=false

## Pass the physics body and a 3D grip socket belonging to any rig.
func grab(item,hand:Node3D,keep_offset=false) -> bool:
 if not can_grab(item) or holds.has(item) or not is_instance_valid(hand):return false
 _unmoor(item)
 item.freeze=true
 item.linear_velocity=Vector3.ZERO
 item.angular_velocity=Vector3.ZERO
 item.collision_layer=0
 item.collision_mask=0
 var offset=hand.global_transform.affine_inverse()*item.global_transform if keep_offset else Transform3D.IDENTITY
 holds[item]={"socket":hand,"offset":offset}
 item.global_transform=hand.global_transform*offset
 picked_up.emit(item)
 return true

func release(item,velocity=Vector3.ZERO,spin=Vector3.ZERO) -> bool:
 if not can_grab(item):return false
 _unmoor(item)
 holds.erase(item)
 item.collision_layer=LOOSE
 item.collision_mask=SCENERY|LOOSE|FURNITURE
 item.freeze=false
 item.sleeping=false
 item.linear_velocity=velocity
 item.angular_velocity=spin
 released.emit(item)
 return true

## Used when a hand or a moving collision knocks a prop free.
func knock(item,impulse:Vector3,world_point:Vector3) -> bool:
 if not can_grab(item) or holds.has(item):return false
 # Compute the initial angular impulse while the body is still frozen.
 # Immediately after switching from kinematic, the physics server can
 # report a zero inverse inertia tensor until the following simulation tick.
 var arm=world_point-item.global_position
 var size=item.get_meta("dimensions")
 var inertia=maxf(.0000002,item.mass*(size.y*size.y+.75*minf(size.x,size.z)**2)/12.0)
 var delta_v=(impulse/item.mass).limit_length(3.6)
 var delta_w=(arm.cross(impulse)/inertia).limit_length(24.0)
 return release(item,item.linear_velocity+delta_v,item.angular_velocity+delta_w)

func bind_touch_area(area:Area3D):
 area.collision_mask|=LOOSE
 area.body_entered.connect(func(item):
  if not can_grab(item) or holds.has(item):return
  var direction=item.global_position-area.global_position
  direction.y=0.09*direction.length()
  if direction.length()<.0001:direction=-area.global_transform.basis.z
  knock(item,direction.normalized()*item.mass*.62,item.global_position+Vector3.UP*item.get_meta("dimensions").y*.44)
 )

func reset_item(item):
 if not can_grab(item):return false
 holds.erase(item)
 item.freeze=true
 item.collision_layer=LOOSE
 item.collision_mask=SCENERY|LOOSE|FURNITURE
 item.linear_velocity=Vector3.ZERO
 item.angular_velocity=Vector3.ZERO
 item.transform=origins[item]
 if fluids.has(item):fluids[item].level=1.0
 if ducks.has(item):
  ducks[item].floating=true
  item.global_transform=ducks[item].target.global_transform*ducks[item].offset
 return true

func reset_map():
 for body in origins:reset_item(body)
 for door in hinges:set_door_open(door,true)
 liquid.clear()
 anim.play("HouseLoop")
 anim.seek(0.0,true)

func _physics_process(dt):
 if not loaded:return
 elapsed+=dt
 for item in holds.keys():
  var h=holds[item]
  if not is_instance_valid(h.socket):
   release(item)
  else:item.global_transform=(h.socket.global_transform*h.offset).orthonormalized()
 for item in ducks:
  var d=ducks[item]
  if d.floating:item.global_transform=d.target.global_transform*d.offset
 for body in fluids:
  var f=fluids[body]
  var up=body.global_basis.y.normalized()
  var ca=clampf(up.dot(Vector3.UP),-1,1)
  var tilt=acos(ca)
  var rim=body.global_position+up*f.height*.471
  var low=Vector3.DOWN+up*ca
  if low.length_squared()<.01:low=body.global_basis.x
  low=low.normalized()
  var edge=rim+low*f.radius
  var capacity=clampf((1.59-tilt)/1.213,0,1)
  var outflow=minf(maxf(f.level-capacity,0.0),dt*(.27+tilt*.64))
  if outflow>0:
   f.level=maxf(0,f.level-outflow)
   spilled.emit(body,outflow)
   f.cooldown-=dt
   if f.cooldown<=0:
    f.cooldown=.018
    liquid.emit_drop(edge,body.linear_velocity*.48+up*.152+low*.28, f.water)
  if is_instance_valid(f.visual):
   var trans=body.global_transform*f.offset
   var h=f.height
   var water=f.water
   # Scale about the bottom of the volume instead of the imported assembly origin.
   var center=body.global_position+up*(h*(-.385+.35*f.level) if not water else h*(-.418+.66*f.level))
   var pos=f.visual.get_aabb().get_center()
   if not water:trans.basis.y*=maxf(.01,f.level)
   trans.origin=center-trans.basis*pos
   f.visual.global_transform=trans
   f.visual.visible=f.level>.01

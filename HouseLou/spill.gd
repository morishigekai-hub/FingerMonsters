## A capped set of ballistic droplets and spreading wet patches.
extends Node3D
var drops=[]
var patches=[]
var surfaces=[]
var rng=RandomNumberGenerator.new()
var bead=SphereMesh.new()
var total_drops=0
func _ready():
 rng.seed=939
 bead.radius=1.0
 bead.height=2.0
 bead.radial_segments=10
 bead.rings=5
 for tint in [Color(.506,.184,.047,.855),Color(.23,.731,.911,.63)]:
  var mat=StandardMaterial3D.new()
  mat.albedo_color=tint
  mat.roughness=.102
  mat.metallic=.123
  mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  surfaces.append(mat)
func _visual(p:Vector3,water):
 var m=MeshInstance3D.new()
 m.mesh=bead
 m.material_override=surfaces[1 if water else 0]
 m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(m)
 m.global_position=p
 return m
func emit_drop(pos:Vector3,v:Vector3,water:bool,splash=false):
 if drops.size()>=148:return
 var m=_visual(pos,water)
 var r=rng.randf_range(.0044,.0085) if not splash else rng.randf_range(.0012,.004)
 m.scale=Vector3(r,r*1.55,r)
 var delta=Vector3(rng.randf_range(-.063,.063),.0,rng.randf_range(-.063,.063))
 drops.append({"node":m,"v":v+delta,"life":1.51,"water":water,"splash":splash})
 total_drops+=1
func _hit(p,n,water,splash):
 if n.y<.55:return
 for patch in patches:
  if patch.water==water and patch.node.global_position.distance_to(p)<.044 and absf(patch.node.global_position.y-p.y)<.007:
   patch.r=minf(.124,patch.r+(.00087 if splash else .0047))
   patch.life=34
   return
 if patches.size()>=92:patches.pop_front().node.queue_free()
 var m=_visual(p+n*.0009,water)
 m.rotation.y=rng.randf_range(-PI,PI)
 m.scale=Vector3(.009,.0011,.008)
 patches.append({"node":m,"r":.009 if splash else .023,"life":34.0,"water":water})
func _physics_process(dt):
 if drops.is_empty() and patches.is_empty():return
 var space=get_world_3d().direct_space_state
 for i in range(drops.size()-1,-1,-1):
  var d=drops[i]
  d.life-=dt
  var p=d.node.global_position
  d.v.y-=9.81*dt
  var q=p+d.v*dt
  var query=PhysicsRayQueryParameters3D.create(p,q,1|4)
  var hit=space.intersect_ray(query)
  if hit or d.life<=0:
   if hit:
    _hit(hit.position,hit.normal,d.water,d.splash)
    if not d.splash and hit.normal.y>.76 and d.v.y<-.82:
     for j in range(2):
      emit_drop(hit.position+Vector3.UP*.002,Vector3(rng.randf_range(-.418,.418),rng.randf_range(.14,.51),rng.randf_range(-.418,.418)),d.water,true)
   d.node.queue_free()
   drops.remove_at(i)
  else:d.node.global_position=q
 for i in range(patches.size()-1,-1,-1):
  var p=patches[i]
  p.life-=dt
  if p.life<=0:
   p.node.queue_free()
   patches.remove_at(i)
  else:
   var size=p.r*minf(1,p.life/2.0)
   p.node.scale=p.node.scale.lerp(Vector3(size,.0011,.81*size),minf(dt*8,1))
func clear():
 for d in drops+patches:d.node.queue_free()
 drops.clear()
 patches.clear()

## Regression check. Run under the Godot project root with --script tests/check_lou.gd
extends SceneTree
var bad = 0
var largest_scale_error = 0.0
var stretch = 0.0
var longest_step = 0.0
var path_length = 0.0
var worst_seam = 0.0

func _initialize():
 call_deferred("run")

func validate(ok:bool, label:String):
 if not ok:
  bad += 1
  print("FAIL ", label)
 else:
  print("OK ", label)

func run():
 var map=load("res://HouseLou/House.tscn").instantiate()
 root.add_child(map)
 await process_frame
 validate(map.loaded,"house loaded")
 if not map.loaded:
  quit(1)
  return
 var kitty=map.kitty
 var skels=kitty.find_children("*","Skeleton3D",true,false)
 validate(skels.size()==1,"one skinned cat replaces the old pieces")
 if skels.size()!=1:
  quit(1)
  return
 var skel=skels[0] as Skeleton3D
 validate(skel.get_bone_count()==36,"36 joints")
 var coat=skel.get_node("Lou Coat") as MeshInstance3D
 var lids=skel.get_node("Lou Eyelids") as MeshInstance3D
 validate(coat.get_node(coat.skeleton)==skel and coat.skin.get_bind_count()==36,"coat and skeleton connected")
 validate(lids.get_node(lids.skeleton)==skel and lids.get_blend_shape_count()==1,"modeled eyelids connected")
 validate(not map.can_grab(kitty) and kitty.find_children("*","CollisionObject3D",true,false).is_empty(),"no grab or static collision shell on cat")
 var num=0
 var lengths={}
 for bone in ["frontLwr.L","frontLwr.R","rearLwr.L","rearLwr.R","frontHorselink.L","frontHorselink.R","rearHorselink.L","rearHorselink.R","rearFoot.L","rearFoot.R","rearToe.L","rearToe.R","frontToe.L","frontToe.R"]:
  var idx=skel.find_bone(bone)
  lengths[idx]=skel.get_bone_rest(idx).origin.length()
 var cam=preload("res://HouseLou/tour.gd").new()
 cam.map=map
 map.add_child(cam)
 for k in [KEY_1,KEY_2,KEY_3,KEY_4]:
  var key=InputEventKey.new()
  key.keycode=k
  key.pressed=true
  cam._unhandled_key_input(key)
  cam._process(0)
  validate(cam.global_transform.is_finite() and abs(map.anim.current_animation_position-{KEY_1:0.0,KEY_2:1.72,KEY_3:31.18,KEY_4:60.18}[k])<0.001,"camera bookmark "+str(k))
 var sp=InputEventKey.new()
 sp.keycode=KEY_SPACE
 sp.pressed=true
 cam._unhandled_key_input(sp)
 validate(map.anim.speed_scale==0.0,"pause animation")
 cam._unhandled_key_input(sp)
 validate(map.anim.speed_scale==1.0,"resume animation")
 var begin=[]
 var prev=Vector3.ZERO
 var total=66*30
 var low=1.0
 var high=0.0
 var max_body=0.0
 var high_first=0.0
 var head=skel.find_bone("head")
 var h0=0.0
 for i in range(total+1):
  var seconds=minf(i/30.0,65.99997)
  map.anim.seek(seconds,true)
  var c=skel.global_position
  if i>0:
   path_length+=prev.distance_to(c)
   longest_step=maxf(longest_step,prev.distance_to(c))
  prev=c
  var opening=lids.get_blend_shape_value(0)
  low=minf(low,opening)
  high=maxf(high,opening)
  for j in range(skel.get_bone_count()):
   var pose=skel.get_bone_global_pose(j)
   if not pose.is_finite():
    bad+=1
   var point=skel.to_global(pose.origin)
   if i==0:begin.append(point)
   if i==total:worst_seam=maxf(worst_seam,point.distance_to(begin[j]))
   largest_scale_error=maxf(largest_scale_error,(pose.basis.get_scale()-Vector3.ONE).abs().length())
   if lengths.has(j):stretch=maxf(stretch,absf(lengths[j]-skel.get_bone_pose_position(j).length()))
   if j==head:
    if i==0:h0=point.y
    if i<150:high_first=maxf(high_first,point.y)
   max_body=maxf(max_body,c.distance_to(point))
   num+=1
 print("Poses ",total+1," joint transforms ",num," path (m) ",path_length," max displacement (m/frame) ",longest_step)
 print("Scale error ",largest_scale_error," leg segment length change ",stretch," seam (m) ",worst_seam," farthest joint (m) ",max_body)
 validate(largest_scale_error<.0001 and stretch<.0001,"constant bone scale and leg lengths")
 validate(worst_seam<.0002 and longest_step<.043 and path_length>31 and path_length<33,"continuous route and loop")
 validate(high_first-h0>.105,"head lifts off the bed")
 validate(high>.98 and low<.01,"eyelids close and open")
 validate(max_body<.85,"all joints stay close to the body")
 print("LOU TEST failures=",bad)
 quit(bad)

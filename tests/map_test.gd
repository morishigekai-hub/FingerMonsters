extends SceneTree
var bad=0
var map
func _initialize():call_deferred("run")
func check(ok:bool,label_text:String):
 if not ok:
  bad+=1
  print("FAIL ",label_text)
 else:print("OK ",label_text)
func run():
 map=load("res://HouseLou/House.tscn").instantiate()
 root.add_child(map)
 for i in range(4):await physics_frame
 print("MAP_READY ",map.loaded, " count ",map.items.size()," fluids ",map.fluids.size()," doors ",map.hinges.size())
 check(map.loaded and map.items.size()>570,"Scene starts with movable props")
 check(map.spawns.size()==4 and map.residents.size()==5,"Four spawn anchors and five resident slots")
 check(map.hinges.size()==5,"Door hinges")
 var grip=Node3D.new()
 root.add_child(grip)
 grip.position=Vector3(7.45,1.008,-2.58)
 for n in map.residents.values():check(not map.can_grab(n) and not map.grab(n,grip) and not map.release(n),"Fixed "+String(n.name))
 check(not map.can_grab(map.kitty),"Cat is excluded")
 var tags={}
 for item in map.items.values():
  var nm=item.get_meta("label")
  if not tags.has(nm):tags[nm]=[]
  tags[nm].append(item)
  if not map.can_grab(item):bad+=1
 print("TYPES ",tags.size())
 var passed=0
 for body in map.items.values():
  if map.grab(body,grip) and map.release(body) and map.reset_item(body):passed+=1
 check(passed==589,"All 589 bodies accept and release the test grip")
 for label_text in ["Dinner fork","Butter knife","Teaspoon","Cookie tin","Jam jar","Cooking tool","Soup tin","Shoe","Sneaker","Folded towel","Tea towel","Bath towel","Toy car","Water glass","Rubber duck","Book","Skateboard"]:
  var body=tags.get(label_text,[null])[0]
  if not body:
   check(false,label_text)
   continue
  var before=body.global_transform
  check(map.grab(body,grip) and body.global_position.distance_to(grip.global_position)<.001 and not map.grab(body,grip) and map.release(body) and not body.freeze and map.reset_item(body) and body.global_position.distance_to(before.origin)<.001,label_text+" pickup, release and return")
 var nphys=0
 for item in map.fluids:
  if is_instance_valid(map.fluids[item].visual):nphys+=1
 check(nphys==8,"Five filled mugs and three water glasses")
 var mug=tags["Mug"][1]
 print("MUG pos ",mug.global_position," volume ",map.fluids[mug].level," mass ",mug.mass)
 check(map.grab(mug,grip),"Grab mug")
 for i in range(10):await physics_frame
 check(map.liquid.total_drops==0,"Upright cup holds drink")
 grip.rotation.z=1.89
 for i in range(125):await physics_frame
 print("SPILL ",map.liquid.total_drops," puddles ",map.liquid.patches.size()," volume ",map.fluids[mug].level)
 check(map.liquid.total_drops>10 and map.liquid.patches.size()>0 and map.fluids[mug].level<.01,"Tilt emits liquid and leaves wet marks")
 var prev=map.liquid.total_drops
 for i in range(17):await physics_frame
 check(map.liquid.total_drops==prev,"Empty cup stops pouring")
 map.reset_map()
 for i in range(8):await physics_frame
 var target=tags["Mug"][3]
 print("KNOCKING ",target.global_position,"mass ",target.mass)
 map.knock(target,Vector3(.94,0,.12)*target.mass,target.global_position+Vector3.UP*.043)
 for i in range(115):await physics_frame
 print("After knock ",target.global_position," UP ",target.global_basis.y," volume ",map.fluids[target].level)
 check(map.fluids[target].level<.85,"Unheld cup knocked off balance and spilled")
 check(map.anim.is_playing() and map.anim.current_animation_length>65.9,"Animation plays")
 var bath=map.house.find_child("Water • Bath",true,false)
 var ha=map.kitty.global_position
 map.anim.seek(17.24,true)
 var a=bath.get_blend_shape_value(0)
 var hb=map.kitty.global_position
 map.anim.seek(17.67,true)
 var b=bath.get_blend_shape_value(0)
 print("CAT ",ha," to ",hb," WAVE ",a," / ",b)
 check(ha.distance_to(hb)>3.2 and abs(a-b)>.02,"Walk and water play together past six seconds")
 map.anim.seek(0,true)
 var at0=map.kitty.global_position
 map.anim.seek(66,true)
 check(map.kitty.global_position.distance_to(at0)<.001,"Cat returns at loop seam")
 map.reset_map()
 var tour=preload("res://HouseLou/tour.gd").new()
 tour.map=map
 map.add_child(tour)
 var views_ok=true
 for i in range(132):
  map.anim.seek(i*.5,true)
  tour._process(0.0)
  if not tour.global_transform.is_finite():views_ok=false
 check(views_ok,"Standalone review camera")
 var door=map.hinges.keys()[0]
 map.set_door_open(door,false)
 for i in range(68):await process_frame
 check(absf(door.rotation.y)<.01,"Door closes")
 map.set_door_open(door,true)
 for i in range(68):await process_frame
 check(absf(door.rotation.y)>1.52,"Door pivots open")
 print("TESTS DONE failures=",bad)
 quit(bad)

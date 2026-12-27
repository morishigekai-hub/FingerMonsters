## Standalone art review only. This camera is never created by a nested HouseLou.
extends Camera3D
var map
func _ready():
 near=.008
 far=45.0
 current=true

# These bookmarks exist only in the standalone preview.
func _unhandled_key_input(event):
 if not event is InputEventKey or not event.pressed or event.echo or not is_instance_valid(map) or not map.loaded:return
 var markers={KEY_1:0.0,KEY_2:1.72,KEY_3:31.18,KEY_4:60.18}
 if markers.has(event.keycode):
  map.anim.speed_scale=1.0
  map.anim.seek(markers[event.keycode],true)
 elif event.keycode==KEY_SPACE:
  map.anim.speed_scale=0.0 if map.anim.speed_scale>0.0 else 1.0
 else:return
 get_viewport().set_input_as_handled()

func _process(_dt):
 if not is_instance_valid(map) or not map.loaded:return
 var t=map.anim.current_animation_position
 var cat=map.to_local(map.kitty.global_position)
 if t<6.1:
  var k=smoothstep(1.25,3.42,t)
  var step_off=smoothstep(4.18,6.2,t)
  frame_view(Vector3(minf(4.926,cat.x+.738-.305*step_off),.488+.108*k,minf(-.184,cat.z+.981)),cat+Vector3(.043-.051*step_off,.144+.146*k+.018*step_off,0),36.0+10.4*k)
 elif t<11.0:
  frame_view(Vector3(4.746,1.52,-.52),Vector3(1.94,.54,-2.47),66)
 elif t<16.0:
  frame_view(Vector3(11.392,1.238,-2.28),Vector3(12.26,.525,-1.355),51)
 elif t<21.8:
  frame_view(Vector3(2.15,1.12,-7.543),Vector3(2.12,.217,-6.466),58)
 elif t<26.4:
  frame_view(Vector3(2.16,1.674,-6.564),Vector3(2.187,.494,-8.6),75)
 elif t<30.5:
  frame_view(Vector3(2.288,.059,-8.106),Vector3(2.337,.141,-8.489),67)
 elif t<34.12:
  frame_view(cat+Vector3(.979,.358,.202),cat+Vector3(.016,.287,0),46.7)
 elif t<40.2:
  frame_view(Vector3(6.346,1.544,-6.44),Vector3(6.504,.22,-8.235),72)
 elif t<44.0:
  frame_view(Vector3(10.78,1.481,-6.48),Vector3(10.91,.291,-8.36),70)
 elif t<48.0:
  frame_view(Vector3(10.864,.131,-6.966),Vector3(10.92,.336,-8.12),67)
 elif t<52.0:
  frame_view(Vector3(7.32,1.574,-4.031),Vector3(7.671,.837,-1.046),66)
 elif t<56.0:
  frame_view(Vector3(8.689,1.22,-2.733),Vector3(9.475,.711,-2.659),72)
 elif t<60.0:
  frame_view(Vector3(6.86,1.59,5.165),Vector3(4.61,1.033,0),55)
 else:
  var k=1.0-smoothstep(62.98,64.75,t)
  frame_view(Vector3(4.198,.488+.108*k,-.184),cat+Vector3(.043,.144+.146*k,0),36.0+10.4*k)
func frame_view(pos:Vector3,target:Vector3,angle:float):
 position=pos
 look_at(map.to_global(target), Vector3.UP)
 fov=angle

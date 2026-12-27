@tool
extends EditorScript
## Optional. Run this script in the Godot editor to recover the source GLB.
func _run():
 var glb := preload("res://HouseLou/model_loader.gd").unpack()
 if glb.is_empty():
  return
 var dest := "user://FingerMonsters-Lou.glb"
 var n := 1
 while FileAccess.file_exists(dest):
  dest = "user://FingerMonsters-Lou-%d.glb" % n
  n += 1
 var out := FileAccess.open(dest, FileAccess.WRITE)
 if not out:
  push_error("Could not create " + dest)
  return
 out.store_buffer(glb)
 out.flush()
 var saved := out.get_position() == glb.size() and out.get_error() == OK
 out.close()
 if saved:
  print("Source GLB saved to ", ProjectSettings.globalize_path(dest))
 else:
  push_error("Could not save the entire GLB")

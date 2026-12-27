# Godot 4 editor helper. The full scene is assembled at run time.
@tool
extends EditorScript
func _run():
 var doc=GLTFDocument.new()
 var state=GLTFState.new()
 if preload("res://HouseLou/model_loader.gd").populate(doc,state)!=OK:
  push_error("Cannot load the house model.")
  return
 var root=doc.generate_scene(state,30.0)
 var scene=PackedScene.new()
 var err=scene.pack(root)
 if err==OK:
  var target="res://HouseLou/DesignPreview.scn"
  err=ResourceSaver.save(scene,target,ResourceSaver.FLAG_COMPRESS)
  if err==OK:
   print("Created ",target)
   EditorInterface.open_scene_from_path(target)
 root.free()

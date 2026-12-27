# Finger Monsters · Lou at Home

## Start here

1. Open the Godot 4 Project Manager and select **Import**. Choose the ZIP, choose an empty destination folder and open the project. If you already unzipped the download, select the extracted `project.godot` file instead.
2. Click **Run Project** (the play triangle) or press **F5**. Give the map time to load. The 66-second camera tour starts with Lou sleeping. The house appears when the project runs, so a bare scene in the editor is expected.
3. Only this download is required. The scene uses the compatibility renderer and GodotPhysics3D. Tested in Godot 4.8. The map contains animations and interaction scripts. Character models, controls and the gameplay loop are separate.

## Try Lou

While the standalone preview is running, click the game view and use these keys. When you instance the house in another scene, this camera and its shortcuts stay off.

| Key | View |
| --- | --- |
| 1 | Sleep and wake |
| 2 | Stretch and step off the bed |
| 3 | Walk down the hall |
| 4 | Turn on the cushion and lie down |
| Space | Pause or continue the animation |

The 66-second loop uses your Bellwhisker model in place of the original cat. Lou has a 36-joint skeleton and modeled eyelids, with motion sampled at 30 frames per second. The coat, normal and roughness maps use the uploaded 2048 × 2048 textures, re-encoded for download size. The map contains the complete motion inside `HouseLoop`. You do not need to add a second cat.

## Adding this to the earlier map project

In Finder copy the entire `HouseLou` folder beside your existing `project.godot`. Keep the old `House05` directory if you want to go back. Open `HouseLou/House.tscn` and use Run Current Scene (Command + R on macOS). To make it the default scene, right-click the new scene in the FileSystem panel and set it as the main scene. Only instance one house at a time.

## Project files

The model in `HouseLou/Model` uses lossless Zstandard compression. Godot unpacks it in memory automatically. It stores the updated geometry, textures and motion in a single model. No separate decompression tool is required.

- For an editor view, open `HouseLou/build_editor_preview.gd` in the script editor and run it as an EditorScript. It creates a separate `DesignPreview.scn`. Use `House.tscn` for live physics.
- To save a copy of the combined house GLB for other tools, run `HouseLou/save_glb_copy.gd` as an EditorScript. The Output panel displays the resulting file path in your project user data folder. This is optional.
- To integrate this map into another Godot project, copy the entire `HouseLou` folder under `res://` and instance `res://HouseLou/House.tscn`. Preserve the folder name and its contents. Set `default_lighting` to false if your project supplies lighting. The standalone tour stays off in a nested instance.
- When exporting a build, include `*.zst,*.json` under the export preset's filters for non-resource files.

## Character integration

This package is the map and its animations. Keep the 12.9 × 10 m interior layout and the 0.05 m player scale. Add your own characters, hands, input and objective logic. Use the four spawn anchors and five resident anchors. Residents must stay outside the pickup system. Keep the doors on Lou’s path open while the cat is walking.

The full Godot map is in this archive. No other archive, library download or paid add-on is needed. For a text-only handoff, share this file, `HouseLou/house.gd`, `HouseLou/spill.gd`, `HouseLou/items.json` and `Map-notes.json`. The binary asset stays in the project on your machine.

## Scale and animation

- The floor is at Y = 0. Use metres. East is +X and the bedrooms lie toward negative Z. The main footprint excludes roof overhangs and the porch.
- `map.spawns` contains Spawn_01 to Spawn_04. Each transform is at foot height. `map.residents` contains Resident_Shopkeeper, Resident_Officer, Resident_Firefighter, Resident_Builder and Resident_Pilot. Parent the corresponding characters to these anchors and keep them out of fm_pickup.
- `HouseLoop` lasts 66 seconds. Lou wakes, stretches, walks about 32.2 m, pauses, turns through the bedrooms and kitchen, and returns to the cushion. The route is keyframed. If doors close or props block it, the cat will follow the recorded path.
- Water repeats every six seconds across the full loop. The bath, Dino Valley river, sink, washbasin, toilet bowl and three bedside glasses have moving surfaces. Ducks bob and turn until picked up. Resetting a duck reattaches it to the current phase.
- `map.anim.seek(seconds, true)` scrubs the animation. For example, seek to 2.6 for the stretch or 33.0 for the hall. The GLB embeds all model textures and this animation. Active spills and physical pickups run in Godot.
- The main project contains no installed playable character or townspeople. The original game brief describes the larger game, including features beyond this map.

## Connect the hands

The root exposes `map_ready`, `picked_up(item)`, `released(item)` and `spilled(item, amount)`. Wait for `map_ready` if `map.loaded` is false. Use an Area3D or RayCast3D with collision mask 2 to find the RigidBody3D under the hand. Layer 1 is static scenery and 4 is the set of five hinged doors. Keep input ownership and multiplayer authority in the character code.

```gdscript
# The caller supplies map, hand_socket, hit_body and tracked velocities.
if map.can_grab(hit_body):
    map.grab(hit_body, hand_socket, true) # Preserve the contact offset.
# When the grip opens
map.release(hit_body, linear_velocity, angular_velocity)
```

| Call | Result |
|---|---|
| map.grab(body, socket, keep_offset) | Returns true on success. Set keep_offset to false to center the prop on the hand. |
| map.release(body, velocity, spin) | Transfers motion to the prop in metres per second and radians per second. |
| map.bind_touch_area(area) | Bind once per contact sensor. A moving hand can knock loose objects without first grabbing them. Keep the contact sensor separate from the reach sensor. |
| map.knock(body, impulse, world_point) | Applies a hit in world coordinates. A hit near a rim produces torque. |
| map.reset_item(body) | Restores the item and refills a drink. |
| map.set_door_open(door, opened) | Animates one body in map.hinges. |
| map.reset_map() | Releases held items, clears liquid effects, restores props and restarts the animation. |

There are 589 pickup bodies across 97 labels. Use `map.items` or the group `fm_pickup`. Metadata keys include id, kind, label and dimensions. In `items.json`, entries marked detail or contents attach to their owner. The three duck proxies are created by the loader. An ID identifies one item in this version. Avoid relying on its order for future versions.

## Simulation and limits

Props start frozen so stacked and hanging objects stay where the artist placed them. The hand calls above activate physics. Five mugs and three bedside glasses have a finite fill level. A tilted drink emits droplets that hit scenery, splash and leave fading wet patches. The liquid effect uses particles, ray tests and a changing fill height. Towels and clothing use damped rigid bodies with their draped shape. No fabric or fluid solver is required.

The scene is a high-detail environment. The GLB contains roughly five million triangles including repeated instances. Profile on the target hardware before VR deployment. Consider hiding or simplifying exterior foliage, adding LODs, and replacing high-detail collision surfaces with boxes. Test character movement, input, networking and headset performance after integration.

To repeat the map-only checks from the extracted root, run the following commands with Godot available on PATH. The script uses a temporary grip transform. It leaves no test objects in the project.

```sh
godot --headless --fixed-fps 90 --path . --script tests/map_test.gd
godot --headless --fixed-fps 90 --path . --script tests/check_lou.gd
```

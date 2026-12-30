# Finger Monsters

Co-op VR for Meta Quest (and desktop): you and your friends are tiny rubber finger monsters escaping a giant house. You climb with your hands like in Gorilla Tag, do favours for the Snap City townspeople, dodge the kid and Lou the cat, and get out through the front door.

Built with Godot 4.8. The house is the **Lou at Home** map in `HouseLou/`.

## Put it on your Quest 3

**One-time setup**

1. Make a free Meta developer account at developers.meta.com (sign in with your Meta account and create an organization when it asks).
2. Turn on developer mode: in the **Meta Horizon** app on your phone, go to **Devices → your Quest 3 → Headset settings → Developer mode** and switch it on. Restart the headset.
3. On your Mac, install **Meta Quest Developer Hub** (MQDH) and sign in with the same account.
4. Plug the Quest into the Mac with a USB‑C cable, put the headset on and allow USB debugging (tick *Always allow*).

**Every new build**

5. On GitHub, open this repo's **Releases** and download `FingerMonsters-Quest.apk` from the newest *Finger Monsters build N*.
6. Drag the APK into MQDH (Device Manager → Apps).
7. In the headset: **App Library → Unknown sources → Finger Monsters**.

Every push to `main` builds a new APK, Mac app and Windows exe automatically (GitHub → Actions). All builds are signed with the same key (`tools/debug.keystore`), so a new APK installs over the old one. That key is only for sideloading. For the Meta store, make your own release key and keep it out of the repo.

## Controls

**Quest (controllers)**

- **Move:** put your hands on the floor or furniture and push or pull, like Gorilla Tag. Let go while you're moving to fling yourself.
- **Grip:** grab things, or hold a door and swing it.
- **Trigger:** use what you're holding: grappling reel, flashlight, parachute, rubber band, brick blaster, radio, toy capsule.
- **Right stick:** snap turn (smooth turning is in the menu).
- **A:** hop, or go back to the start when you're caught.
- **B or Y:** play dead.
- **Left trigger with an empty hand:** push to talk in co-op.
- **Menu button:** menu.

**Quest (hand tracking):** put the controllers down. A fist is grip and a pinch is the trigger.

**Graphics (menu):** Ultra is the default: sharper than the headset's normal resolution, no blurry edges, 4x anti-aliasing, sun shadows and full detail at every distance, at 72 Hz. High is a little lighter. Balanced is the light 90 Hz look from the first builds. If Ultra can't keep a smooth frame rate, the game steps down by itself once and tells you; a level you pick yourself stays.

**Mac or PC:** W/S crawl · A/D turn · mouse to look · hold the left or right mouse button and drag to move that hand · Space hop · G grab, or open/close a door · F use · P play dead · T talk · C third-person camera · R respawn when caught · Esc menu.

## The game

- **Snap City:** catch the robber on Main Street and the officer lends you the **grappling reel**. Talk to the builder for a **ladder** and the pilot for a **parachute**. Bring the shopkeeper something lost under a bed (a marble) and you get a **brick blaster**. Rubber bands are on the sketchbooks.
- **The kid:** you'll hear footsteps first. The kid walks to whatever room you're in, opens the door and looks around. If you move while the kid can see you, you get dropped in the rescue jar on the dresser. Hide or play dead. In co-op, a teammate can let you out by touching the jar.
- **Lou the cat** walks her 66-second route through the house. She's solid: she shoves you and props out of her way, and you can climb onto her for a ride.
- **The North Line train** and the **crane** carry you if you stand on them.
- **Seven toy capsules** are hidden around the house. Each one unlocks a new monster in the menu.
- **Escape:** open the front door and reach the porch.

## Co-op

The relay server is in `server/`. To run it on Render, choose **New → Blueprint** and pick this repo; `render.yaml` sets everything up. The game connects to `wss://finger-monsters.onrender.com` by default. If Render gives your server a different address, change it on the Mac menu (Co-op server box), and in `Game/net.gd` and `Game/ui.gd` for the Quest. Then everyone picks the same room (A, B or C). The first player in a room runs the kid for everyone.

## A new map

1. Replace `HouseLou/Model/House-Lou.glb.zst`. If the map maker also sends a new `house.gd` or `items.json`, replace those too.
2. Push. GitHub runs `tools/quest_map.mjs`, which trims the map for the Quest:
   - drops the outdoor ground cover,
   - simplifies the densest meshes,
   - merges the still scenery room by room.

   This took the Lou map from 5.0 million triangles to 1.6 million, and from 1,649 objects to 865.

The game finds things by name, so keep these names in a new map:

- items `FM0001_...`
- doors `... • lever`
- `Lou • master`
- `Spawn_01`–`04` and `Resident_...`
- `Locomotive 05` and `Passenger carriage 1`–`5`
- `Crane • pulley and sling`

To try the trimming on your own computer: `npm ci --prefix tools`, then `node tools/quest_map.mjs HouseLou/Model/House-Lou.glb.zst HouseLou/Model/House-Lou-Quest.glb`. Without that file, the game unpacks the full map when it starts, which is fine on a computer.

## Working on it

- Open `project.godot` in Godot 4.8 and press F5 to play on the computer.
- Gameplay test: `godot --headless --fixed-fps 90 --path . --script tests/game_test.gd`
- To export to the Quest from your own Mac, you need:
  - Android Studio's SDK,
  - JDK 17,
  - the *Godot OpenXR Vendors* plugin from the Asset Library.

  The GitHub build does all of this for you.

| File | What it does |
| --- | --- |
| `Game/player.gd` | Your body and hands: Gorilla Tag movement, grabbing, controllers, hand tracking, mouse and keyboard |
| `Game/monster_hand.gd` | The monster arms and hands you see: elbows, palms, fingers that curl with grip and trigger |
| `Game/shapes.gd` | Helpers for the rounded kid and the minifigure robber |
| `Game/tools.gd` | Grappling reel, flashlight, parachute, rubber band, blaster, ladder, radio |
| `Game/kid.gd` | The kid's visits, spotting you, the rescue jar |
| `Game/town.gd` | Townspeople, their favours, the robber, your NPC teammates |
| `Game/lou.gd` | Lou's collision |
| `Game/toys.gd` | Train and crane |
| `Game/doors.gd` | Doors: grab, push, yank |
| `Game/capsules.gd` | Toy capsules and unlocks |
| `Game/ui.gd` | Menu, goals, messages (wrist panel and pointer in VR) |
| `Game/net.gd` | Co-op and proximity voice |
| `Game/g.gd` | Shared settings, tuning, save data, sounds |
| `Game/game.gd` | Starts everything; graphics levels (Ultra, High, Balanced) |
| `Characters/Characters.glb` | Townspeople and the four monster figures |
| `tools/quest_map.mjs` | Trims a map for the Quest |
| `server/` | Co-op relay |

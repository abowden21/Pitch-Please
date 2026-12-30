# Pitch Please

A 1–4 player co-op camping game about pitching one shared physical tent and keeping it standing through an escalating storm.

![Pitch Please main menu](docs/screenshots/menu.jpg)

[Meadow Camp](docs/screenshots/meadow.jpg) · [Storm and campfire](docs/screenshots/storm.jpg) · [Asset guide](assets/README.md)

## Current playable slice

- First-person player controller with animated first-person arms and mallet
- Soft-body tent cloth
- Physical tent pole and pegs
- Five-step tent setup progression
- Corner-to-peg attachment
- Grab and drag interactions
- Storm start gated on completed setup
- Steam lobby hosting and invitations using App ID 480
- Host-authoritative tent physics
- Storm phase director
- Setup progress, timed weather phases and a wind gauge
- Results screen and three-level progression
- Original stylized camper rig with locomotion animations and cosmetic color variants
- Low-poly alpine clearing with grassy cliffs, pines, flowering shrubs and toadstools
- Camp chair, cooler, firewood, backpack, lanterns and a campfire with animated flames and embers
- In-game “How to play” overlay

## Art notes

The orange tent uses a stitched canvas material on the moving soft body. The detailed `tent_canopy.glb` remains hidden until it can follow the cloth solver. Scenery and camp furniture are decorative. The tent, pegs, pole and mallet retain their existing interactions.

## Controls

- **WASD / Arrow keys:** move
- **Mouse:** look
- **Space:** jump
- **Left mouse:** grab / release
- **Mouse wheel:** adjust grab distance
- **Shift:** sprint
- **E / Interact:** hammer action

## Setup steps

1. Lift the tent fabric.
2. Raise the center pole.
3. Hook the front corners.
4. Hook the back corners.
5. Survive the storm.

## Run from source

Download and extract the source ZIP or clone the repository. Import `project.godot` in **Godot 4.8**, let the asset import finish, then press **F5**. All runtime models, art and fonts are included. Blender is only needed to edit or regenerate the models.

- **Solo** — Choose **Solo Play** with Steam open or closed.
- **Co-op** — Sign in to Steam for App ID 480 testing. Choose **Host Lobby**, then **Invite Friends**. The host selects **Start Game** once everyone has joined.
- **Quick visual check** — Open **How to Play**, close it with Escape and start solo. Check the canvas corners, look right for the campfire and gear, then watch the HUD as setup progresses. The main storm brings rain. **Next Camp** advances to Pine Ridge and Storm Point.

## Build desktop releases

Install the matching Godot 4.8 export templates in **Editor → Manage Export Templates**. On macOS, run the following from the repository root. The script imports the project before exporting and uses `.tools/bin/godot`, `godot` on PATH or the standard Godot application in `/Applications`. Set `GODOT` to the executable path for a custom installation.

```sh
./build.sh
```

The script creates both archives.

- `build/Pitch Please.zip` — macOS universal app bundle
- `build/Pitch Please Windows.zip` — Windows x86_64 executable with the required Steam runtime libraries

## Development policy

See [AGENTS.md](AGENTS.md).

# Pitch Please

A 1–4 player co-op camping game about pitching one shared physical tent and keeping it standing through an escalating storm.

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
- Weather HUD
- Results screen and three-level progression
- Original stylized camper rig with locomotion animations and cosmetic color variants
- Original tent hardware, campsite props, trees, rocks, campfire, backpack, lantern, and mallet
- In-game “How to play” overlay

## Art notes

- The detailed `tent_canopy.glb` is staged as a hidden visual overlay.
- It is not yet driven by the soft-body cloth solver, so the physics cloth remains the visible tent surface in this build.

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

1. Open the project in Godot 4.8.
2. Run the main scene.
3. Use **Host Lobby** to create a Steam friends-only lobby.
4. Use **Invite Friends** to open the Steam overlay.
5. Use **Start Game** to load the tent lab.

Steam must be running and signed in for App ID 480 testing.

## Build standalone proof-of-concept builds

```sh
./build.sh
```

This produces:

- `build/Pitch Please.zip` — macOS universal app bundle
- `build/Pitch Please Windows.zip` — Windows x86_64 executable with the required Steam runtime libraries

## Development policy

See [AGENTS.md](AGENTS.md).

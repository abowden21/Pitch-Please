# Pitch Please

A 1–4 player co-op camping game about pitching one shared physical tent and keeping it standing through an escalating storm.

## Current playable slice

- First-person player controller
- Soft-body tent cloth
- Physical tent pole and pegs
- Corner-to-peg attachment
- Grab and drag interactions
- Steam lobby hosting and invitations using App ID 480
- Host-authoritative tent physics
- Storm phase director
- Weather HUD
- Results screen and replay flow
- Original stylized camper rig with locomotion animations and cosmetic color variants
- Original tent hardware, campsite props, trees, rocks, campfire, backpack, lantern, and mallet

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

# Pitch Please asset kit

Original stylized camping artwork created for **Pitch Please**. The kit uses chunky silhouettes, flat colors and faceted geometry. The game loads its models, art and fonts from the project. Godot can import everything offline without Blender.

## Files and polycounts

Counts are evaluated Blender triangles / source vertices before glTF splits vertices for hard normals and material boundaries. Triangle counts were also verified through Godot 4.8's imported meshes. Each `.glb` has a matching editable `.blend` in `assets/blender`.

| Asset | Triangles | Vertices | Description |
| --- | ---: | ---: | --- |
| `camper.glb` | 7,896 | 4,084 | Expressive 2.03 m camper with beanie, scarf, jacket, mittens, trousers, and trail boots. One skinned mesh and a 20-joint deform rig. |
| `first_person_arms.glb` | 4,844 | 2,546 | Shoulder-origin teal sleeves, an open left mitten, a right mitten gripping the matching camp mallet, an eight-joint rig, and three camera-safe action clips. |
| `tent_pole.glb` | 1,384 | 718 | 1.85 m gently relaxed composite pole with eight ferrules, color-coded sleeves, and end caps. |
| `tent_peg.glb` | 684 | 350 | 28 cm forged stake with tapered point, open top hook, orange grip, and stamped eye detail. |
| `tent_mallet.glb` | 1,312 | 670 | Wood-handled camp mallet with rubber head, striking faces, grip ribs, and wrist lanyard. |
| `tent_canopy.glb` | 9,869 | 5,409 | 2.2 × 2.4 m visual ridge tent with subtly rippled fabric, closed door, zipper, panel seams, modeled stitch dashes, reinforced corners, metal grommets, tie-outs, and ridge vents. |
| `pine_tree.glb` | 820 | 450 | Four-tier irregular pine silhouette, faceted needle color planes, exposed roots, bare branches, and tapered trunk. Scale uniformly for size variation. |
| `rock.glb` | 80 | 42 | Efficient asymmetric granite boulder with a flattened base and sparse moss-colored faces. |
| `campfire.glb` | 1,060 | 598 | Eleven-stone fire ring, ash bed, charcoal, and three crossed logs with cut ends. The separate firelight scene animates the flames. |
| `backpack.glb` | 2,929 | 1,517 | Hiking pack with bedroll, padded shoulder straps, hip belt, side and front pockets, compression straps, buckles, zippers, and carry handle. |
| `lantern.glb` | 1,844 | 952 | Classic teal lantern with warm emissive chimney, protective cage, top vent, adjustment knob, and arched carry handle. |

## Campsite additions

The new props each use one static mesh. The Blender source and exported GLB share the names below. Triangle counts are from the exported meshes.

| Model | Triangles | Where it appears |
| --- | ---: | --- |
| `camp_chair.glb` | 1,042 | Teal folding chair with rust trim facing the fire. |
| `cooler.glb` | 1,576 | Orange cooler with two mugs and a thermos by the chair. |
| `firewood.glb` | 3,428 | Bundled logs and chopping stump near the lantern. |
| `alpine_shrub.glb` | 940 | Flowering bushes around the edge of the clearing. |
| `toadstools.glb` | 568 | Small clusters of red and orange mushrooms among broad leaves. |

- `scenes/tent_lab.tscn` places the gear, lights, rain and `scenes/firelight.tscn` particles. Only the storm phase triggers rain.
- `scenes/meadow.tscn` builds the surrounding ridges, bluffs, clouds and vegetation with a fixed seed. Repeated mesh parts use Godot MultiMeshes. The distant terrain is scenery beyond the original 40 m square play area.
- `assets/materials/clearing.gdshader` colors the ground. `canvas.gdshader` draws seam lines, binding and corner patches in the existing cloth UVs.
- `assets/ui/` contains the menu illustration, hand-lettered SVG title, PNG splash, icons and shared theme. The illustration was generated for this project with OpenAI image generation. The [Nunito font](https://github.com/googlefonts/nunito) ships with its [SIL Open Font License](ui/fonts/OFL.txt).

## Camper animation clips

All clips are separate named animations in `camper.glb`, sampled at 24 fps, with no root motion. They can be selected directly in a Godot `AnimationTree`.

| Clip | Duration | Intended use |
| --- | ---: | --- |
| `idle` | 4.00 s | Looping breathing and small head/arm motion |
| `walk` | 1.33 s | Looping opposite arm/leg walk |
| `run` | 1.00 s | Looping faster run with forward lean |
| `jump` | 2.00 s | Crouch, launch, airborne pose, and landing |
| `grab` | 1.33 s | Two-handed reach and hold |
| `hammer` | 1.67 s | Raised-arm mallet strike |
| `lift` | 2.00 s | Squat and two-handed lift |
| `stumble` | 2.00 s | Off-balance recovery with arm swing |

The source camper includes four jacket color material slots: deep teal (exported default), rust, mustard, and plum. The GLB mesh also carries a `color_variants` extras field listing those choices. Additional variant materials remain in `camper.blend` for editing or creating Godot material overrides.

## First-person arms

`first_person_arms.glb` contains `idle` (4.00 s looping), `grab` (1.33 s), and `hammer` (1.67 s) clips sampled at 24 fps. All clips start and end on the same rest pose and have no root motion. The asset origin is the upper-chest/shoulder center, so the scene root can be attached directly to a `Camera3D`; adjust its local offset for the game's field of view and near plane.

The right mitten includes a matching held mallet in the separate `held_tent_mallet_mesh` skinned mesh. Hide that mesh when the gameplay controller supplies its own tool visual; leave it visible for an immediately usable mallet pose. The mallet follows the `mallet` bone and remains aligned with the grip during all clips.

## Scale, orientation, and use

- Authored in meters; glTF exporter unit scale is 1.0.
- Blender sources are Z-up with character/front details facing **+Y**.
- GLBs are Y-up and face **-Z**, matching Godot's conventional forward direction.
- Grounded assets have their origin at the base or ground center. The tent pole is centered along its length. `first_person_arms.glb` instead uses an upper-chest/shoulder-center origin.
- `tent_canopy.glb` is a visual overlay/replacement mesh, not a physics cloth or collision setup.
- `campfire.glb` intentionally contains no animated flame, particles, or light source.
- `lantern.glb` uses a restrained emissive material; add a Godot `OmniLight3D` when illumination is needed.
- `assets/blender/.gdignore` keeps editable source files out of Godot's Blender import pipeline. Import the GLBs instead.

## Rebuilding

`assets/blender/build_assets.py` builds the original props and camper. The first-person arms have a separate `build_first_person_arms.py` generator. `asset_manifest.json` records evaluated counts and animation names. The script uses only Blender's built-in Python API:

```sh
.tools/blender/Contents/MacOS/Blender -b --factory-startup --python assets/blender/build_assets.py
```

For the five campsite additions, run the separate generator from the project root with Blender 4.5 or later. It writes the editable files to `assets/blender/` and the matching runtime models to `assets/models/`.

```sh
blender -b --factory-startup --python assets/blender/build_camp_props.py
```

Presentation cameras and lights are included in the `.blend` files for convenient previewing but are excluded from GLB export.

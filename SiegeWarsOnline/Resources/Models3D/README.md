# SiegeWars 3D asset bundle

glTF 2.0 assets for SceneKit via GLTFKit2. `manifest.json` lists every file with triangle count, bounds, role, source and clips.

## Conventions
- Units are meters, +Y up, models face +Z. Ground is y = 0.
- Models are `.gltf` + `.bin` with shared textures in `<category>/textures/`. Keep the folder layout intact (XcodeGen folder reference, `type: folder`).
- No glTF extensions, no Draco/meshopt/KTX2, no vertex colors, one UV set. Opaque textures are JPEG; alpha-masked foliage is PNG with `alphaMode: MASK`.
- `glass` and `glow` are the only materials using a base color factor.

## Buildings
- One model per `BuildingKind`, named exactly after the enum case. `footprintTiles` is the game footprint; about 3 m per tile. Fit to the footprint using `boundsMin`/`boundsMax`.
- `mill` has child node `Sails` (spin around local Z); `waterworks` has child node `WaterWheel` (spin around local X).
- `wall` runs along X and tiles every 3 m. `gate` spans 9 m along X. `fisher` has stilts down to y = -2.
- `construction` is a scaffold for the constructing phase. `prop_*` are loose props.

## Nature
- `oak_*`, `pine_*`, `spruce_*` map to `TreeSpecies`; scale them down for sapling/growing stages and use `stump` for stumps.
- Foliage materials: `leaves_*`, `flowers`, `grass`.

## Characters
- Each character is one skinned mesh on a shared 65-bone rig. Weapons and tools are baked in.
- Clips live in `anims_male.glb` / `anims_female.glb` (see `animationLibrary`). GLTFKit2 addresses tracks by bone name (`/<bone>.orientation`), so attach the `SCNAnimationPlayer` to the character's root node.
- GLTFKit2 makes every clip repeat forever. For clips in `oneShotClips`, set a single repetition. Durations in seconds are in the manifest.
- `SpearThrust` and `BowShoot` are simple procedural IK clips.

## Animals
- Clips are embedded in each file. `doe` is textured but has no Walk clip; `deer` is flat-shaded and has one.

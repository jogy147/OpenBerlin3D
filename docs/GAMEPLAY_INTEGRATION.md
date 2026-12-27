# Gameplay prototype branch – integration checklist

This branch is NOT OpenBerlin3D 1.0. It is an independently tested gameplay
vertical slice, ready for integration with the art branch. The existing city
preview remains the default project scene to avoid overwriting the pipeline.

## Run now

From a clone containing the baseline Blender pipeline:

```bash
bash tools/night_build.sh --fixture
godot --path . --editor --import --quit
godot --path . res://scenes/gameplay.tscn
```

The gameplay prototype uses explicitly synthetic geometry and generic props.
It can also run without Blender assets using simple fallback geometry.

Controls: WASD / arrows or left stick, E / A interact, F / X fictional
arcade action, Space / Y jump, Shift / RB sprint, C / B brake, M / Back
cycle missions, Esc / Start pause, F5/F9 save/load. Right mouse turns
camera. No physical gamepad validated yet. One authorized car and two
fictional unauthorized vehicles; no real-world theft procedure. Police
currently use direct chase movement, not a road network or navmesh.
Pedestrians follow simple local routes. Missions use generic map markers,
not real addresses. Character is a segmented placeholder.

## Implemented systems

- Third-person walking, sprinting, jump, animation and ground collision.
- Three vehicles; entry and exit, speed, steering, braking, impact damage.
- Fictional unauthorized vehicle interaction, 0–5 wanted levels,
  police pursuit, timeout and arrest reset.
- Three basic missions, reward, money, reputation, abstract inventory.
- Six pedestrians; simple day/night sun-angle progression.
- HUD, pause, keyboard and mapped Xbox inputs, versioned progress save.
- Automated tests for state transitions, movement, car, police and save.

## Integration tomorrow

1. Keep generated files and the baseline city preview separate from
   gameplay sources until both branches are backed up. Run the existing
   map import and gameplay tests independently.
2. Merge only tested gameplay sources or the gameplay branch. Do not copy
   generated fixture as real Berlin geometry, or overwrite new art.
3. Build a world adapter from validated tile manifest, explicit world
   spawn and safe road anchors. Currently gameplay scene uses local
   fixture coordinates; these are **not real coordinates**. Connect
   streaming and per-tile colliders, including building shells.
4. Replace placeholder character and car art with original rigged
   assets, keeping player body and car dimensions/collision independent.
5. Build actual navmesh/road network, lawful virtual traffic rules,
   pedestrian routing, vehicles and police navigation. Add real landmarks.
6. Extend missions and fictional economy, animation, sound, interior
   zones, controller menus and remapping; improve camera and car physics.
7. Test on target laptop under graphics load. No release label 1.0
   until playtest, bug fixes, performance and save compatibility pass.

## Test

```bash
export XDG_DATA_HOME="$(mktemp -d)"
export XDG_CONFIG_HOME="$(mktemp -d)"
godot --headless --path . --fixed-fps 60 --script tests/verify_gameplay.gd
```

Game save persists cash, reputation, health and completed missions, not
active position, mission, car ownership or wanted state. No save data
from OpenFootball3D is used.

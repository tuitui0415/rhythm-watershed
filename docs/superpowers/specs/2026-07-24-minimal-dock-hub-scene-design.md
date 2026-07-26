# Minimal Dock Hub Scene Design

**Date:** 2026-07-24
**Status:** Approved for implementation
**Scope:** Dock strategy Phase 3A only

## 1. Authority and goal

This specification refines Phase 3 of
`2026-07-24-dock-strategy-layer-design.md`. It creates the first editable dock
hub scene and its reusable navigation controller without integrating sailing
or changing the fishing scene.

The user grants one-time authorization to create and edit exactly:

`fishing-flow/scenes/dock_hub.tscn`

This authorization does not include `project.godot`, an existing scene, or any
additional `.tscn` file. The user-authored fish preview scenes remain
untouched and untracked.

## 2. Scene layout

The dock uses the approved compact composition:

```text
                 water
                 canoe
                   ↑
                gangplank
                   |

  warehouse                         shop
  fish display                    rod display

small map sign
regional fish hint

                   ↑
             overview camera
```

The central path remains empty. The canoe and gangplank form the main forward
target. The warehouse is on the left, the shop on the right, and the smaller
map sign sits in the left foreground, closer to the overview camera than the
warehouse.

Warehouse and shop are open-front sheds. The player never enters a separate
interior scene.

## 3. Interaction and camera flow

The hub has five stable view states:

- `overview`;
- `map`;
- `warehouse`;
- `shop`;
- `canoe`.

The overview camera sees all four interaction targets. A physical `Area3D`
captures a left mouse click and emits intent to `DockHubController`. The
controller requests one transition to the matching fixed camera anchor.
Repeated input is ignored while the shared camera controller is locked.

Each focused area contains a local physical return object. Clicking it returns
to `overview`; there is no text-only return button.

This stage ends at the canoe/gangplank focus view. It does not switch scenes,
start the world beat, create a sailing controller, or begin fishing.

Ordinary transitions default to `0.6s` and remain Inspector-tunable within the
approved `0.4–0.8s` range.

## 4. Attention and feedback

Before each click:

- **attention target:** warehouse display, shop counter, map sign, or canoe
  gangplank;
- **next player action:** click the physical target with the left mouse button;
- **anticipation:** the hovered target lifts, sways, or brightens locally;
- **confirmation:** the camera moves to a fixed close view and the target
  occupies the primary viewing area.

Ambient motion remains small and presentation-only:

- the map sign sways;
- warehouse bubbles rise;
- shop rods move slightly;
- the moored canoe bobs.

These animations never mutate session data. Missing optional ambient
animation does not block navigation.

## 5. Strategy display boundary

The standalone scene represents a fresh application run:

- the warehouse display is empty;
- map entries use undiscovered silhouettes rather than fish identity;
- the shop shows the two configured rods and their prices.

The scene-facing presentation reads copied records through exported
references. It does not create a parallel economy or write catches, coins,
inventory, ownership, sales, or purchases. A later integration stage connects
the real `FishingSessionCoordinator` and refreshes these displays from its
signals.

## 6. Architecture

`DockHubController` owns:

- the current stable view state;
- click-intent routing;
- camera-anchor lookup through exported paths;
- transition locking;
- local return routing;
- stable diagnostics and editor configuration warnings.

It reuses `CameraTransitionController` for virtual-time interpolation and
`WorldHoverFeedback3D` for physical hover feedback. Presentation components
use exported node paths and never hard-code the scene hierarchy.

The authorized scene owns composition, primitive gray-box meshes, fixed camera
anchors, interaction areas, collision shapes, and tunable materials. Visual
placement remains editable in Godot.

## 7. Error handling

Invalid target IDs, missing camera anchors, invalid camera-controller wiring,
or clicks during a transition return stable errors and do not partially change
the stable view state.

Scene-facing scripts expose `_get_configuration_warnings()` for every critical
reference and emit each runtime diagnostic at most once.

## 8. Testing

TDD covers:

- every stable target routes to the correct anchor;
- clicks are rejected while a transition is active;
- state changes only after the camera reaches the endpoint;
- every focused view can return to overview;
- invalid target and incomplete wiring remain stable;
- the scene contains the four physical targets in the approved arrangement;
- the warehouse starts empty, map records stay anonymous, and two rods remain
  visible;
- no scene switch, world-beat start, fishing flow, or economy write exists;
- the full Godot 4.7 project gate remains green.

Manual verification covers readable composition, camera comfort, hover
clarity, ambient-motion restraint, and whether all four targets are visible
from overview.

## 9. Completion boundary

This stage is complete when `dock_hub.tscn` can be opened and run directly,
the four physical targets and return flow work, and automated wiring and
navigation checks pass.

It does not make the dock the project main scene and does not connect the canoe
to the existing fishing world. Those require a later, separately approved
integration stage.

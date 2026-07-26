# Dock Mouse-Ray Ownership Fix Design

**Date:** 2026-07-24
**Status:** Approved

## Purpose

Fix the playable Demo paths where a large physics `Area3D` receives the mouse
ray before the smaller visible action target. The visible world object must own
the click the player expects, without changing gameplay, camera composition, or
rhythm rules.

## Confirmed root causes

- In canoe focus, `World/Canoe/InteractionArea` encloses
  `World/Canoe/BoardingTarget`. The primary canoe area receives the ray first,
  repeats the already-focused canoe request, and prevents boarding.
- At the sailing dock proxy, `DockingZone` is a body trigger but remains mouse
  pickable. It can receive the ray before `DisembarkTarget` after alignment.
- The four overview targets and four focused-view return targets currently
  pass real first-hit physics-ray tests.
- The two selectable fishing rods are spatially separated from each other and
  from the canoe body, but lack an equivalent first-hit regression.

The two untracked fish-presentation preview scenes are outside the playable
Demo route and are not part of this change.

## Interaction ownership

### Dock hub

`DockHubController` gains exported references to the four primary overview
interaction areas. A primary area is mouse pickable only when all of these are
true:

- dock interaction is enabled;
- no camera view transition is pending;
- the stable dock view is `overview`.

After a focused view commits, all primary areas have mouse picking disabled
and collision layer `0`. The active local return target is then the sole return
action for warehouse, shop, map, and canoe focus. In stable canoe focus, the
boarding target and canoe return target remain separately available.

Returning to the stable overview restores every primary area's remembered
collision layer and mouse picking. Transition failure must preserve the last
stable ownership state.

Scene-facing paths remain exported and configuration warnings name missing or
invalid primary targets. No node path is hard-coded in the controller.

### Sailing dock proxy

`DockingController` keeps `DockingZone` active for `body_entered` detection but
forces its mouse picking off. This does not change its physics collision layer,
alignment trigger, or canoe detection.

`DisembarkTarget` remains hidden and unpickable before exact alignment. After
alignment it becomes visible and pickable, with its `input_event` wired to the
disembark flow. Unbinding the runtime hides and disables it as before. The
automated contract verifies this eligibility/lifecycle and wiring; the physical
viewport first-hit remains a manual embedded-game check.

## Player feedback

- **Attention target:** the visible yellow boarding or disembark marker.
- **Next action:** hover and left-click that marker.
- **Anticipation:** the existing marker hover scale/lift animation.
- **Confirmation:** the existing boarding or return camera transition begins.

No text button, new prompt, new visual asset, or layout change is added.

## Full interaction audit

Real physics-ray regressions cover:

1. four overview primary targets;
2. four focused-view return targets;
3. canoe boarding target in stable canoe focus;
4. both selectable fishing rods from the playable fishing camera, aimed at
   each rod collision-shape center.

The sailing disembark regression instead covers its live-scene eligibility and
lifecycle before and after exact alignment, preserves `DockingZone`'s body
trigger/layer while making it non-pickable, and verifies the actual
`DisembarkTarget.input_event` wiring into flow. It is not an automated
viewport first-hit claim.

The tests also prove inactive primary, boarding, and disembark areas do not
remain mouse pickable. Rhythm cards are excluded because they use physical
Space input rather than mouse picking.

## Authorized files and preservation

The user gave one-time authorization to modify
`fishing-flow/scenes/dock_hub.tscn` for this ray-ownership fix and audit. The
fix may also modify the relevant scripts and automated tests. It must not
modify `demo_game.tscn`, `fishing_world_slice.tscn`, or either untracked
fish-presentation preview scene. The earlier Godot auto-save rewrite of
`dock_hub.tscn` was explicitly discarded before this work.

## Verification

Development follows RED/GREEN TDD:

- first reproduce boarding interception with a real physics ray and the
  disembark ownership/lifecycle failure in the live scene;
- add the rod first-hit audit and lifecycle contracts;
- implement the minimum ownership changes;
- run focused controller and scene regressions;
- run `./scripts/check_project.sh`;
- run a three-second `demo_game.tscn` headless smoke test;
- update factual evidence if final test totals change.

Manual verification still checks hover readability and clicking the yellow
boarding/disembark markers in Godot's embedded game view.

### Approved verification deviation — 2026-07-25

The required runtime behavior is unchanged: the visible yellow marker must own
the player's physical click. The automated method has one approved limitation:
Godot 4.7 `PhysicsDirectSpaceState3D.intersect_ray()` ignores
`input_ray_pickable`, and the 4.7 headless viewport did not dispatch `Area3D`
viewport input after injected mouse events. Therefore the regression suite uses
real physics rays for collider ordering and separately verifies live-scene
eligibility/lifecycle plus the actual `DisembarkTarget.input_event` scene
wiring into flow. It must not claim an automated viewport first-hit proof for
the disembark click. Manual embedded-game clicking of the yellow boarding and
disembark markers remains required.

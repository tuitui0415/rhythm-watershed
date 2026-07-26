# Click-Target Safe Framing Design

**Date:** 2026-07-25
**Status:** Approved

## Purpose

Keep every current mouse-operated dock target visible in the camera framing
where the player is expected to use it. Fix the aligned disembark marker that
can sit outside the embedded game's visible frame, while preserving the
world-object UI style and all existing navigation behavior.

## Scope

The safe-framing contract covers only targets that currently receive mouse
input:

- warehouse, shop, map, and canoe primary targets in dock overview;
- the active local return target in each focused dock view;
- canoe return and boarding targets in stable canoe focus;
- the disembark target after exact sailing-dock alignment.

Warehouse fish models and information, shop rod displays and prices, and map
information remain display-only. This work does not make them interactive.

Rhythm cards remain physical Space input and are outside this mouse-framing
contract.

## Player feedback

- **Attention target:** the visible yellow boarding, disembark, or return
  marker, or the visible overview world object.
- **Next action:** hover and left-click the target.
- **Anticipation:** the existing hover scale/lift response.
- **Confirmation:** the existing navigation, boarding, or disembarking camera
  transition starts.

No text button, new prompt, new material, new target size, or runtime marker
movement is added.

## Safe viewport contract

A target passes only when its projected center:

1. is inside the active camera frustum; and
2. lies inside the inclusive screen rectangle from `12%` to `88%` of the
   viewport width and height.

Tests use the real packed scenes, real camera anchors, virtual transition
completion, and a rendered viewport size. They evaluate the camera state in
which each target is active and mouse pickable:

- overview camera for the four primary dock targets;
- each committed focused camera for its local return target;
- stable canoe focus for both canoe return and boarding;
- exact sailing-dock alignment for disembarking.

Invisible, inactive, or display-only content is not counted as an action
target. The contract checks target centers rather than the full invisible
collision volume, because the large overview `Area3D` shapes intentionally
enclose visible world objects.

## Scene change

The RED integration test found that the overview center of
`World/MapSign/InteractionArea` projected left of the safe viewport. The
whole `World/MapSign` root may therefore move only from
`Vector3(-6, 0, 3)` to `Vector3(-5.8, 0, 1.6)`. This transform was selected
from an in-memory candidate scan because it preserves every overview and map
return first ray hit while retaining at least 19 pixels of safe-view margin
at the test viewport. Its children, camera anchor,
materials, sizes, animation, collision shapes, and signal wiring stay
unchanged.

`fishing-flow/scenes/demo_game.tscn` may move only
`SailingDockProxy/DisembarkTarget` far enough inward that its center satisfies
the aligned fishing camera's safe viewport contract. Its material, size,
collision shape, hover behavior, visibility lifecycle, and signal wiring stay
unchanged.

The user gave one-time exact authorization to make both scene-transform
changes in `fishing-flow/scenes/dock_hub.tscn` and
`fishing-flow/scenes/demo_game.tscn` for this framing task.

No authorization is granted here to modify `fishing_world_slice.tscn`,
`project.godot`, or any other `dock_hub.tscn` composition.

## Architecture and behavior boundaries

- Framing is authored in scene transforms and verified by tests; targets do
  not auto-clamp or move at runtime.
- `DockHubController`, `DockingController`, and `DemoGameFlowController`
  retain their existing state ownership and signals.
- Mouse pickability, collision layers, body detection, inventory, economy,
  fishing rules, camera transition timing, and rhythm behavior do not change.
- The earlier approved headless limitation remains: automated checks prove
  target framing, eligibility, lifecycle, and signal wiring, but not physical
  viewport mouse dispatch or subjective click feel.

## TDD and verification

1. Add safe-viewport assertions for every target named in this specification.
2. Observe RED for the aligned disembark marker before changing the scene.
3. Confirm existing dock overview, local return, and boarding targets either
   pass or identify the exact target that requires separate authorization.
4. Move only the authorized disembark target and confirm GREEN.
5. Run the focused dock/demo scene regressions.
6. Run `./scripts/check_project.sh`.
7. Run a three-second `demo_game.tscn` headless smoke test.
8. Manually run the project with F5 and verify hover/click behavior for
   boarding and disembarking in the embedded game view.

Automated success does not replace the final manual click check and does not
prove Windows/macOS export support.

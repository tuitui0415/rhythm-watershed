# World Slice Visual and Control Polish Design

**Date:** 2026-07-23
**Status:** Implemented; automated verification complete
**Scope:** Current playable world slice only

## 1. Goal

Correct five observable problems in the current playable slice without changing fishing rules:

1. nearby water must not render over the rhythm cards;
2. A must turn the canoe left and D must turn it right from the player's view;
3. the float and fishing line must appear only after the cast lands;
4. returning from a stopped cast-ready pose to sailing must not snap the rod back to the canoe;
5. both first-person hands must use 65% of their current visual size and sit slightly lower.

This work preserves the continuous world beat, four-stage flow, card count, judgment windows,
fish behavior, stamina, rewards, input audio, card-change preview, and `CatchResult` contract.

The user grants one-off authorization for this task to modify
`fishing-flow/scenes/fishing_world_slice.tscn`. The matching scene factory must stay aligned so a
future rebuild does not restore the defects.

## 2. Rhythm-card visibility

### Attention contract

- **Attention target:** the current four rhythm cards.
- **Next action:** press Space according to the visible card and continuous world beat.
- **Anticipation:** the existing beat pulse and selected-card change-preview shake remain intact.
- **Confirmation:** existing press motion and non-text grade feedback remain intact.

The cards stay as camera-following 3D content. They are not converted to a `CanvasLayer`, second
camera, or text-heavy interface. The translucent panel and clear rhythm symbol must participate in
depth in a way that prevents the farther transparent water surface from compositing over them.
Nearer intended foreground content may still overlap them according to the existing composition.

The fix belongs in the reusable packed card template construction and the matching template stored
in the current scene. Raising the cards away from the waterline is not accepted as the primary fix,
because it would depend on the current camera and location.

## 3. Canoe steering

The physical mappings remain:

- A -> `canoe_turn_left`
- D -> `canoe_turn_right`

The controller converts those actions into a player-view steering axis before passing it to the
pure motion model. Pressing A while moving forward must make the bow and view turn left; pressing D
must make them turn right. The motion model keeps one documented mathematical heading convention,
and the input adapter owns the Godot/world-axis sign conversion.

Reverse movement keeps the same simple yaw convention as forward movement. This Demo does not add
vehicle-style reverse steering, strafing, or a new control mode.

## 4. Float and line lifecycle

The float and line are hidden in sailing, while stopped, while the four-card cast spell is hidden or
visible, and during an incomplete or failed cast attempt.

The successful external cast produces the existing `cast_landed` domain event. Presentation uses
that event to reveal the float. `FishingLine3D` mirrors the resolved float visibility, so float and
line appear together and the line never points to an invisible float.

On recall, escape, caught-result cleanup, reset, movement cancellation, and return to sailing, both
return to the hidden baseline. The float still hides during the existing fish-reveal result moment.
No new gameplay event, delay, splash mechanic, or cast judgment is introduced.

## 5. Rod return transition

The instant jump is caused by reparenting the selected rod visual directly from the camera-following
mount back to its canoe rack transform. The corrected transition must:

1. preserve the rod's current world pose when it is reparented to its original canoe parent;
2. tween its local transform to the captured rack transform over `0.22` seconds;
3. lower the visible hands during the same interval, then hide and restore their baseline;
4. keep the rod attached to the moving canoe throughout the return tween;
5. cancel or finish safely if a new pose request arrives, without transform drift or duplicate
   ownership.

The return duration is an exported positive rig tuning value. Domain state and canoe control change
immediately as before; the short animation is presentation-only and cannot delay movement, world
beats, selection, or fishing state.

## 6. Hand scale

Both first-person hand roots use a uniform `0.65` scale relative to the current generated hand
geometry. The hands root is moved slightly downward to preserve a clear view of the boat bow, rod,
float, tension meter, and cards. The existing rounded mitten style, material, left/right spacing,
and fishing-motion animation remain unchanged.

The scale and position must match in the current saved scene and
`FishingWorldSliceTreeFactory`. This task does not replace the hands with authored models.

## 7. Architecture and files

Expected responsibilities:

- `CanoeController`: convert A/D actions to the correct player-view steering sign.
- `FishingDemoPresenter`: reveal the float on `cast_landed` and restore the hidden baseline.
- `FishingLine3D`: mirror endpoint visibility without changing line geometry.
- `FishingFirstPersonRig3D`: own the presentation-only rod return tween and hand exit motion.
- `FishingWorldSliceTreeFactory`: generate corrected card materials, hidden float, and 65% hands.
- `fishing_world_slice.tscn`: store the same approved values and material behavior used by the
  playable main scene.

Presentation continues to consume domain events and cannot mutate judgment, stamina, rewards, or
inventory.

## 8. TDD and verification

Automated RED-first coverage must prove:

1. the A action produces a left player-view turn and D produces a right turn;
2. the generated float and line begin hidden;
3. `cast_landed` reveals the float and line visibility follows it;
4. reset and return to sailing restore the hidden baseline;
5. `show_sailing()` starts a rod return tween instead of immediately snapping to the rack;
6. deterministic Tween stepping reaches the original local rack transform, hides and restores the
   hands, and accumulates no drift on repeated transitions;
7. the generated and saved hand transforms use the approved 65% size;
8. the generated and saved card presentation uses the approved depth behavior;
9. scene wiring, full fishing flow, continuous world beat, rhythm cards, and current input audio
   still pass their existing tests.

Tween tests use deterministic `custom_step`; rhythm tests use virtual time. The final gate is
`scripts/check_project.sh /Applications/Godot.app/Contents/MacOS/Godot`.

Automated tests cannot establish whether the 65% hands, 0.22-second return, or final card contrast
feel correct in motion. The handoff must therefore include a five-item manual route matching the
reported defects.

## 9. Out of scope

- New hand, canoe, rod, float, water, or card art.
- A separate UI camera, `CanvasLayer`, or viewport architecture.
- Cast splash particles or new sound effects.
- Vehicle-style reverse steering, strafing, or camera steering.
- Changes to rhythm judgment, BPM, card content, fish logic, economy, warehouse, or save data.

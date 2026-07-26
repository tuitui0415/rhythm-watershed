# Dock-to-Fishing Session Loop Design

**Date:** 2026-07-24
**Status:** Approved in interview; scene authorization pending
**Scope:** Dock strategy Phase 3B

## 1. Authority and goal

This specification refines
`2026-07-24-dock-strategy-layer-design.md` and follows the completed minimal
dock hub stage. It connects the dock to the existing fishing slice while
preserving one in-memory session across boarding, fishing, and returning.

The playable loop for this stage is:

> dock overview → board → sail and fish → return to the dock → disembark →
> observe the refreshed warehouse

The catch is written to session data when `catch_ready` is emitted. There is
no carrying, unloading, handover, or warehouse-entry animation for the fish.

This design does not itself authorize a `.tscn` or `project.godot` edit.
Implementation requires separate one-time authorization for each exact scene
or project file named in the implementation plan.

## 2. Completion boundary

This stage is complete when the player can:

1. start at the dock with no running world beat;
2. focus the canoe and click a physical boarding gangplank;
3. enter the existing sailing and fishing experience;
4. catch a fish that is accepted exactly once by the current-run session;
5. return to a visible dock target while no formal fishing attempt is active;
6. let the canoe align, click the physical disembarking gangplank, and return
   to the dock overview;
7. see the warehouse refresh from the retained session;
8. board again with a new world-beat clock without losing session data.

Selling fish, buying rods, and persistence across application restarts remain
outside this stage.

## 3. Runtime composition

A persistent `DemoGameRoot` owns the application-level state. The dock remains
loaded beneath it. The existing fishing slice is instantiated only after the
boarding transition completes and is released only after disembarking
completes.

This separation has three consequences:

- the dock does not run the world beat;
- every boarding creates a fresh fishing-world beat clock;
- the session coordinator outlives every fishing-world instance.

The sailing space contains only a lightweight dock silhouette, a visible
return landmark, an alignment target, and a docking trigger. It does not
duplicate the full warehouse, shop, and map composition.

The project starts through the persistent root rather than directly through
the fishing slice. The fishing slice remains independently runnable for
focused manual testing.

## 4. Application state and ownership

`DemoGameFlowController` owns these stable states:

- `dock`;
- `boarding`;
- `sailing`;
- `docking`;
- `disembarking`.

Only the controller changes these states. Presentation nodes emit player
intent and never directly create catches, mutate the session, or start a
fishing attempt.

`FishingSessionCoordinator` initializes its store independently of a fishing
world. It can attach to one active world controller, consume copied
`catch_ready` values, and detach when that world is released. Attaching the
same world twice is idempotent. Detaching or refreshing presentation never
clears the store.

`DockingController` owns only the docking trigger and virtual-time alignment.
It can disable canoe control and move the canoe toward one configured
transform. It never changes fishing state, world-beat values, inventory, or
rewards.

`WarehousePresenter` reads copied warehouse entries from the session
coordinator. It listens to `session_changed` and also performs one refresh
when the dock becomes stable after disembarking.

## 5. Boarding flow

The canoe focus contains two distinct physical targets:

- the gangplank boards the canoe;
- a dock-side plank returns to the dock overview.

This prevents a canoe inspection click from committing the player to sailing.
`Esc` remains a secondary return fallback.

Boarding uses the following sequence:

1. the player clicks the gangplank while the canoe view is stable;
2. dock interaction locks;
3. the dock camera follows a short Inspector-tunable transition of
   `0.8–1.2s` toward a matched bow view;
4. the fishing slice is instantiated and its world controller is attached to
   the persistent session;
5. its camera becomes current at the matched view;
6. a new world-beat clock starts on a complete beat;
7. sailing control unlocks.

There is no long walking animation, character model, or full-screen menu.

## 6. Sailing, fishing, and catch storage

The existing sailing, casting, waiting, struggle, hooked cue, reeling, result,
and return-to-sailing rules remain unchanged.

When a successful catch emits `catch_ready`, the session coordinator accepts
the copied result immediately. That event is the only catch write. Returning
to the dock and refreshing the warehouse do not add another fish.

Recall, escape, failed attempts, docking, and disembarking do not write a
catch. After the existing result hold returns the fishing world to ordinary
sailing, the player may continue fishing or return to the dock.

## 7. Docking and disembarking

The sailing view keeps a readable physical dock silhouette or lamp landmark.
It is a navigation target rather than a text button.

The docking trigger behaves as follows:

1. while a formal attempt or result is active, the trigger does nothing;
2. during ordinary sailing, entering it changes the application state to
   `docking`;
3. manual canoe control locks;
4. the canoe moves, slows, and rotates toward one configured alignment
   transform using virtual-time interpolation;
5. the disembarking gangplank becomes visible and pickable only after
   alignment completes;
6. clicking it starts a short matched-camera transition back to the dock;
7. the dock overview becomes interactive;
8. the fishing world detaches from the session and is released;
9. the warehouse refreshes from the retained session.

Entering the docking trigger never aborts an active fishing attempt. Returning
without a catch is valid and leaves the session unchanged.

## 8. Warehouse refresh boundary

This stage adds only the read-only warehouse projection required to confirm
the loop:

- one representative model for each discovered species;
- owned count as `×N`;
- one or two preference-card symbols;
- a subdued discovered display when the owned count is zero.

The warehouse uses existing fish presentation catalog entries, strategy
queries, and rhythm symbols. It does not sell fish, start practice, or teach
the fishing flow.

No fish appears to travel between the canoe and warehouse. The stable dock
view simply reflects current session data.

## 9. Critical interaction feedback

### Boarding

- **Attention target:** the gangplank near the focused canoe.
- **Next action:** click the gangplank.
- **Anticipation:** a small lift or material pulse.
- **Confirmation:** interaction locks and the camera moves toward the bow.

### Returning

- **Attention target:** the dock silhouette or lamp landmark.
- **Next action:** steer into its docking region.
- **Anticipation:** the landmark remains readable from the normal sailing
  range.
- **Confirmation:** canoe control yields to a visible short alignment motion.

### Disembarking

- **Attention target:** the gangplank revealed after alignment.
- **Next action:** click the gangplank.
- **Anticipation:** a small lift or pulse.
- **Confirmation:** the camera returns to the dock and warehouse presentation
  refreshes.

These effects are presentation-only. No catch-transfer animation is added.

## 10. Error handling

- Missing required scene resources or node contracts leave the application in
  its last stable state and emit one clear diagnostic.
- Repeated clicks or movement input during boarding, docking, or disembarking
  are ignored.
- A fishing-world creation failure restores the stable canoe focus rather
  than entering a partial sailing state.
- A docking failure restores ordinary sailing control without changing the
  session.
- Attaching, detaching, or refreshing twice is idempotent.
- Warehouse presentation failure does not remove or rewrite session data.

Scene-facing dependencies and tuning remain exported and produce
`_get_configuration_warnings()` when wiring is incomplete.

## 11. Testing

TDD uses virtual time and deterministic scene doubles where practical.
Automated coverage verifies:

- legal and rejected application-state transitions;
- repeated transition input is harmless;
- world creation happens only after boarding completes;
- the world beat is absent at the dock, new on each boarding, continuous
  throughout one fishing-world lifetime, and absent again after disembarking;
- docking is rejected throughout active fishing and result states;
- docking alignment reaches the exact configured transform;
- `catch_ready` writes one copied fish exactly once;
- recall, escape, return, refresh, and duplicate attachment do not write fish;
- session data survives fishing-world release and a second boarding;
- application restart creates the approved empty session;
- warehouse entries update after return with the correct model identity,
  count, and preference symbols;
- existing fishing-core tests remain unchanged and passing;
- authorized scene wiring has no configuration warnings.

Manual verification covers dock landmark readability, camera continuity,
alignment stiffness, gangplank clarity, and whether the warehouse visibly
updates without implying a transfer animation.

## 12. Explicit exclusions

- fish carrying, unloading, handover, or warehouse-entry animation;
- sales, purchases, shop selection, or rod ownership changes;
- save files or cross-restart persistence;
- character models, walking, navigation meshes, or elaborate cinematics;
- changes to rhythm judgment, fish behavior, fishing outcomes, or rewards.

# Fish Models and Reusable Presentation Design

**Date:** 2026-07-24
**Status:** Approved for implementation
**Scope:** Dock strategy Phase 2 only

## 1. Authority and goal

This specification refines Phase 2 of
`2026-07-24-dock-strategy-layer-design.md`. It does not alter fishing judgment,
fish behavior, stamina, rewards, session economy, environment values, or the
four-stage fishing flow.

The goal is to deliver four visible, independent, replaceable rounded low-poly
fish models plus reusable world-space presentation components. The user can
inspect them in an unsaved editor-generated preview before the dock scene is
integrated.

## 2. Explicit non-goals

This phase does not:

- edit or create a `.tscn` file;
- edit `project.godot`;
- integrate the dock, map, warehouse, shop, canoe, boarding, or docking;
- execute real sale or purchase transactions from presentation;
- start or stop the world beat;
- add persistence, tutorial, warehouse practice, or new gameplay content;
- replace the anonymous struggle shadow with a revealed species model.

Phase 3 remains the only dock-scene integration phase and requires a fresh,
one-time authorization for each concrete scene task.

## 3. Selected model approach

The approved approach is a GDScript procedural model factory. It combines
low-segment primitive meshes into a stable `Node3D` contract and does not
serialize model scenes.

Alternatives were rejected for this phase:

- standalone GLB generation would increase tooling, import, and visual QA cost;
- four model `.tscn` files would require specific scene authorization and add
  editor-managed assets before their reusable interface is proven.

Each presentation profile contains:

- `fish_id`;
- an optional replacement `PackedScene`;
- a procedural shape kind;
- primary, secondary, accent, eye, and silhouette colors;
- default uniform scale;
- icon framing and display scale values.

Instantiation always prefers a valid replacement `PackedScene`. Otherwise it
uses the procedural factory. Gameplay and session code depend only on
`fish_id`, never on model children or asset paths.

## 4. Stable model contract

Every procedural fish returns one root with these semantic groups:

- `Body`;
- `Head`;
- `TailPivot`;
- `Fins`;
- `Eyes`;
- optional `SpeciesDetails`.

Presentation animation targets only these stable groups. Mesh implementation
can change without changing consumers.

The four silhouettes are:

- **crucian carp:** tall rounded body, short mouth, gold-silver palette;
- **catfish:** broad flat head, long body, visible paired barbels;
- **stream trout:** tapered body, forked tail, readable spot pattern;
- **snakehead:** robust elongated body, large mouth, dark band pattern.

The shared style uses soft volumes, low segment counts, moderate eye
exaggeration, simple materials, and readable silhouettes without extreme toy
proportions. Individual size uses uniform root scale. Weight does not deform
the mesh.

Unknown fish IDs, invalid replacement scenes, or procedural build failure use
one identity-neutral fish silhouette. Each actionable configuration problem is
reported once and does not block valid species.

## 5. Presentation catalog and model host

`FishPresentationCatalog` is a Resource separate from the gameplay strategy
catalog. It validates unique fish IDs, complete Demo coverage, finite positive
scales, valid colors, and supported procedural shapes.

`FishModelHost3D`:

- accepts a `fish_id` and discovered state;
- obtains the presentation profile;
- shows the silhouette while undiscovered;
- creates the colored species model only when discovered;
- supports a reveal transition without changing discovery state itself;
- clears and replaces its previous model safely;
- emits one diagnostic per unresolved configuration issue.

The host never reads or writes inventory, coins, ownership, fish behavior, or
judgment.

## 6. Reusable world-space components

### 6.1 World-space information

`WorldSpaceInfoDisplay3D` receives copied presentation data and renders only:

- names where necessary;
- `×N`;
- weight;
- price;
- specialist multiplier;
- existing rhythm-card symbols.

A formatter converts the Phase 1 map, warehouse, individual-fish, and rod
projection dictionaries into stable presentation records. Formatting has no
transaction side effects.

### 6.2 Hover feedback

`WorldHoverFeedback3D` uses exported target references and tuning values. Hover
may apply a small scale, sway, or material pulse. Leaving hover, resetting, or
replacing a target restores the exact recorded baseline transform and color.

### 6.3 Confirmation feedback

`WorldConfirmationFeedback3D` presents already-decided outcomes:

- success: bounce or brief highlight;
- failure: localized shake or dim;
- reveal: scale-and-settle emphasis.

It never confirms a transaction by itself.

### 6.4 Camera transition

`CameraTransitionController` accepts start, optional midpoint, and end
transforms. Ordinary transitions default to `0.6s` and remain
Inspector-tunable.

While moving:

- repeat transition requests are rejected;
- interaction remains locked;
- deterministic interpolation reaches exact endpoints;
- input is restored only after completion;
- cancel or reset returns to a defined stable transform.

A pure transition model exposes virtual-time sampling so automated tests never
wait for real Tween time.

## 7. Attention and feedback contract

Before each world-space interaction:

- **attention target:** the hovered fish, information board, or physical
  object;
- **next action:** mouse click to select;
- **anticipation:** small scale, sway, outline, or material pulse;
- **confirmation:** reveal bounce, success highlight, or localized failure
  shake.

Text remains secondary. Card meanings use the existing rhythm symbols.

## 8. Unsaved preview generator

A safe EditorScript builds an unsaved preview root containing:

- one camera and simple lighting;
- four separated display plinths;
- the four procedural fish models and names;
- sample world-space information records;
- hover and reveal demonstration wiring;
- a camera transition between overview and a selected fish;
- a visible local return object.

The generator creates only an in-memory scene. Its source must not call scene
packing, scene saving, project-setting mutation, or main-scene replacement.
The user may inspect and tune the generated nodes in the editor.

## 9. Data flow and error boundaries

The approved direction is:

```text
Phase 1 read-only projection
        -> presentation formatter
        -> model host / world-space information
        -> hover, reveal, confirmation, and camera animation
```

Presentation consumes copied snapshots and emits player intent. Session
services remain the only authority for catch ingestion, sale, purchase, coins,
inventory, discovery, and ownership.

Invalid presentation data produces stable errors or configuration warnings.
It does not partially modify domain state, reuse an obsolete model, or prevent
other display records from rendering.

## 10. Testing contract

TDD must cover:

- four fish IDs produce distinct stable model structures;
- crucian carp has a tall body, catfish barbels, trout spots, and snakehead
  bands;
- valid replacement `PackedScene` takes priority over procedural generation;
- invalid or absent models fall back to a silhouette with one diagnostic;
- undiscovered state never instances or exposes the colored species model;
- formatter output preserves map, warehouse, fish, and rod meanings without
  mutating source snapshots;
- hover, reveal, confirmation, cancel, and reset restore exact baselines;
- virtual-time camera tests cover start, midpoint, exact end, locking, and
  reset;
- scene-facing scripts expose references and tuning and report incomplete
  editor wiring;
- the preview generator builds a valid in-memory tree and contains no save,
  pack, or project mutation calls;
- the complete Godot 4.7 gate remains green.

## 11. Completion boundary

Phase 2 is complete when the four replaceable procedural models and reusable
presentation components are test-verified and inspectable through the unsaved
preview generator.

Completion does not mean the main game contains a playable dock, warehouse,
shop, map, docking sequence, or boarding transition. Those remain Phase 3.

# Procedural Fish Geometry Fit Design

**Date:** 2026-07-24
**Status:** Approved for implementation
**Scope:** Geometry correction for the four Phase 2 procedural fish models

## 1. Goal and authority

This specification refines
`2026-07-24-fish-models-and-presentation-design.md`. It corrects separated
primitive parts without changing fish identity, colors, presentation data,
gameplay, economy, or scene composition.

The four existing fish remain rounded low-poly procedural models. This work
does not create or edit a `.tscn` file or `project.godot`.

## 2. Root cause

The current shape records place heads, tails, eyes, spots, and bands as if the
ellipsoid arguments were half extents. The ellipsoid helper instead applies
those arguments as full node scale on a unit-diameter sphere. Bodies and heads
therefore render at half their intended dimensions while their part offsets
remain unchanged, producing visible gaps and floating details.

Root-level `model_scale` cannot fix this because it scales both the primitives
and the gaps uniformly.

## 3. Selected correction

`_add_ellipsoid` treats its vector argument as local half extents and converts
it to the scale required by Godot's unit-diameter `SphereMesh`.

`_add_sphere` passes its radius as equal half extents. This keeps eyes and
decorative spots at their requested radius after the ellipsoid correction.

Existing species-specific positions, colors, semantic node groups, and catalog
`model_scale` values remain unchanged. Box primitives continue to use full
mesh sizes.

The rejected alternatives are:

- recalculating every part position against the accidentally undersized
  ellipsoids, which would preserve inconsistent units and make future tuning
  fragile;
- adding dynamic skeletal anchors, which is unnecessary for the Demo and
  increases model complexity.

## 4. Geometry contract

For carp, catfish, trout, and snakehead:

- body and head bounds overlap or touch on the local X axis;
- at least one tail primitive overlaps or touches the body on the local X axis;
- paired eyes intersect the head surface instead of floating clear of it;
- trout spots intersect the body surface;
- snakehead bands intersect the body surface;
- the existing semantic tree and distinguishing species details remain intact.

Touching comparisons allow a small floating-point tolerance. Tests inspect
generated geometry rather than hard-coding a screenshot or editor viewport.

## 5. Verification

TDD adds failing geometry-fit assertions before changing the factory. Focused
tests must then pass for all four species, followed by the complete Godot 4.7
project gate.

Manual inspection uses the existing unsaved preview generator. Editor gizmos
and collision overlays are not part of the runtime result. The user-authored
saved preview scene, if present, is preserved and excluded from this change.

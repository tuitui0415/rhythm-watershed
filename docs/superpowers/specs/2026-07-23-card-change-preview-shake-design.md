# Card Change Preview Shake Design

**Date:** 2026-07-23
**Status:** Superseded in timing by `2026-07-23-rhythm-pacing-and-safe-card-telegraph-design.md`; its animation-layer isolation remains implemented.
**Scope:** Struggle-row card-change anticipation only

## 1. Goal

Only old cards whose types will change visibly shake. The motion must be unmistakable in the
playable 3D scene, remain synchronized with the current environment beat, and never replace or
interrupt the player's input feedback. The current timing is per card: two beats before that
card's next activation, shake for half a beat, then reveal and keep the new symbol readable for
one and a half beats.

This refines the existing `cards_will_change -> change_preview` presentation path. It does not
change fish personality, selected indices, row timing, judgment, stamina, rewards, or card
replacement rules.

## 2. Attention sequence

1. **Attention target:** only old cards selected by the FishBehavior change plan.
2. **Next action:** the player continues completing the current card normally.
3. **Anticipation:** each selected old card oscillates horizontally with a small Z-axis rotation
   starting two beats before its own activation; unselected cards and the whole row remain still.
4. **Information reveal:** after half a beat, the new symbol replaces that card and remains
   stable for one and a half beats before normal judgment at activation.

Entering struggle may still use the approved whole-row shake. Ordinary row changes must not.

## 3. Motion architecture

`RhythmCardView3D` uses two independent animation layers:

- Existing input, beat, grade, entrance, and exit motion continues to animate the inner
  `animated_root_path` node.
- Change preview animates the outer `RhythmCardView3D` root position and Z rotation with its
  own Tween.

This separation is required because the player can press the final card while its replacement
preview is running. A hit or confirmation may replace the inner motion Tween, but must not stop
the outer preview Tween.

The card records its layout-assigned base position and rotation after configuration. Preview
motion is relative to those values and restores them exactly on completion or cancellation.

## 4. Timing and tuning

The Presenter derives every selected card's preview duration from its semantic preview/reveal
timestamps. The rail validates the target index and passes that half-beat duration to the
selected card view.

Default motion:

- three complete left/right cycles;
- horizontal offset exposed as a positive card-view export;
- Z rotation exposed in degrees as a positive card-view export;
- total duration equals half of the current environment beat;
- a final settle restores the exact base transform before replacement.

The number of cycles, offset, and rotation are Inspector-tunable defaults on
`RhythmCardView3D`. They do not require a scene edit for the current packed card template;
the existing template receives the script defaults.

Invalid or missing duration uses the exported positive `change_preview_fallback_seconds` value
(`0.4` seconds by default). Invalid indices remain ignored. Repeated preview commands replace the previous preview
without accumulating transform drift.

## 5. Data flow

```
FishingFlow per-index cards_will_change(preview_us, reveal_us, activation_us)
    -> FishingDemoPresenter change_preview(index, duration_seconds)
    -> RhythmCardRail3D selected old-card view only
    -> RhythmCardView3D outer-root shake Tween
    -> card_change_revealed(index, new_card) incremental replacement
```

The semantic event continues to be emitted only when at least one card actually changes.

## 6. Verification

TDD must first prove the current lift/scale implementation is insufficient, then verify:

1. Presenter derives preview duration from each card's preview/reveal timestamps and keeps the selected index.
2. Only selected real card roots move and rotate; unselected cards remain at base transform.
3. Preview reaches a non-zero intermediate transform and returns exactly to base at completion.
4. Calling hit or confirmation during preview does not stop the outer shake.
5. Repeated preview does not accumulate position or rotation drift.
6. Real-flow preview starts two beats before each selected card's own activation, reveal occurs
   half a beat later, and ordinary mutation emits no whole-row shake.
7. Existing card feedback, judgment, stamina, rewards, and scene configuration tests remain
   unchanged.

All animation tests use deterministic Tween stepping or direct virtual time; they do not wait for
a real beat.

## 7. Out of scope

- Changing fish mutation counts or guaranteeing a mutation after every row.
- Whole-row shake redesign.
- New particles, audio cues, materials, card art, or scene hierarchy changes.
- Perfect/Good/Miss text or grade-specific input sound.

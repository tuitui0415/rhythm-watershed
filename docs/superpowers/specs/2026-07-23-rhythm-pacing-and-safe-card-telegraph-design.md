# Rhythm Pacing and Safe Card Telegraph Design

**Date:** 2026-07-23
**Status:** Implementation landed; focused and full-gate verification complete; manual playtest and export verification pending
**Scope:** Demo environment pacing, bite wait duration, and struggle-card reaction time

## 1. Goal

Reduce the playable Demo's current difficulty and short attempt length without changing its
judgment windows, fish/player stamina, damage, rod multipliers, fish personality axes, reward
rules, or four-stage flow.

The change has three outcomes:

1. lake and river world beats remain distinct but both become slower;
2. waiting for a bite becomes a meaningful part of an attempt;
3. every changed struggle card visibly reveals its new action before the player must perform it.

This specification refines the pacing and card-change timing in the existing gameplay,
continuous-row-transition, and card-preview specifications. Their remaining rules stay in force.

## 2. Demo pacing values

The two playable environment endpoints become:

| Environment | BPM | Base min/max wait thresholds | Cards per segment |
| --- | ---: | ---: | ---: |
| Calm lake | 30 | 10/25 seconds | 4 |
| River | 50 | 10/25 seconds | 4 |

The existing spatial blend remains continuous while the canoe moves. Each emitted world beat
still uses the rounded integer BPM, stopping still freezes the current tempo, and a completed
cast still locks one attempt-long environment snapshot.

The bite scheduler keeps its approved behavior:

- a Perfect waiting-card result may reduce the effective minimum wait;
- Good and Miss do not change the minimum;
- the bounded seeded bite roll remains active between the effective minimum and maximum;
- the maximum guarantees a bite in a reasonable bounded time and is not described as merely
  preventing an infinite wait.

Fish stamina, player stamina, Perfect/Good damage, Miss damage, integrity weights, and rod damage
multipliers remain unchanged. Slower BPM naturally lengthens cast, struggle, and reel phases;
the larger wait range lengthens the attempt without adding more failure pressure.

## 3. Safe per-card telegraph rule

### 3.1 Player-facing rule

Fish personality and the attempt seed continue to decide whether cards change, how many change,
which positions change, and which new card types replace them. The presentation time is not a
second unconstrained random roll.

For every selected card position, use that position's next absolute activation beat:

1. two beats before activation, the old card begins a local shake;
2. the shake lasts half a beat;
3. after the half-beat shake, that card flips or otherwise clearly reveals the new symbol;
4. the new symbol remains stable for the remaining one and a half beats;
5. when the cursor reaches the card, the already-visible new symbol is judged normally.

This makes the random target positions create varied preview beats while retaining one stable,
learnable reaction-time contract.

At 30 BPM the shake begins about 4 seconds before input and the new symbol is readable for
about 3 seconds. At 50 BPM the corresponding times are about 2.4 seconds and 1.8 seconds.
These are Demo defaults subject to manual feel testing; automated tests prove the beat
relationships rather than claiming the visual timing feels final.

### 3.2 General timing model

Let `activation_beat` be the absolute world-beat index on which a selected replacement must be
performed. Then:

```text
preview_start_beat = activation_beat - 2
reveal_time         = preview_start_time + 0.5 * current_beat_duration
activation_time     = time of activation_beat
```

The attempt's locked integer BPM and aligned beat grid are the only timing source. Half-beat
microseconds use one stable integer-rounding rule shared by domain events, presentation, and
tests. Animation frames and observation time never re-anchor the schedule.

For a one-card-per-beat cyclic segment of length `N`, a card's previous activation is `N` beats
before its next activation. Therefore the strict rule requires `N >= 3`: the old occurrence is
already complete before the two-beat preview begins. The playable Demo remains at four cards.
Future formal environments may use any length of at least three without changing the algorithm.
The generic rhythm core may continue supporting smaller test segments, but a scene-facing formal
environment that enables fish mutation must warn or reject a segment length below three.

### 3.3 Multiple random replacements

The existing fish behavior generates distinct target indices, so distinct card positions also
have distinct next activation beats. Applying the same two-beat offset therefore gives distinct
preview beats; selecting two or more cards cannot make their logical reveal schedules overwrite
one another.

For a four-card example where positions 1 and 3 change:

| Target | Previous use | Preview begins | New symbol revealed | New symbol judged |
| --- | --- | --- | --- | --- |
| Position 1 | current row beat 1 | current row beat 3 | current row beat 3.5 | next row beat 1 |
| Position 3 | current row beat 3 | next row beat 1 | next row beat 1.5 | next row beat 3 |

Position 3 crossing the visual row boundary is not a deferred mutation: its replacement still
becomes active on that position's immediately following use. The row is a presentation grouping;
absolute activation beats are the gameplay authority.

## 4. Architecture and data flow

`FishBehavior` remains responsible only for seeded personality-driven next-card selection. A
small domain scheduler converts each changed index into an immutable future-card schedule:

```text
FishBehavior next pattern
    -> changed indices and replacement card types
    -> absolute activation beat per index
    -> preview at activation - 2 beats
    -> reveal after half a beat
    -> RhythmCore judges replacement at activation beat
```

`FishingFlow` owns and emits the schedule because it owns the aligned beat grid and current/future
segment state. Presentation receives semantic preview and reveal events; it never invents a
target, shifts an activation beat, or changes a card used by judgment.

The visible rail may temporarily contain a revealed future card alongside still-old future
positions. That is intentional. The cursor and current-card feedback remain authoritative for
the player's immediate action. Full-row replacement at a boundary must not overwrite a card's
scheduled preview/reveal state.

Pending schedules are canceled on hook, escape, recall, reset, or any other terminal transition.
Pause/resume shifts their external timestamps with the existing aligned grid and must not reroll
targets or replay completed previews.

## 5. Attention and feedback contract

- **Attention target:** the card under the cursor remains the current action; only a selected
  future card receives the local shake.
- **Next player action:** continue performing the current visible card on the continuous world
  beat.
- **Anticipation:** a selected future card shakes exactly two beats before its activation.
- **Information reveal:** after half a beat, the new rhythm symbol becomes clear and stable.
- **Confirmation:** when the cursor later reaches that position, normal press color, motion, and
  input sound confirm the action; no Perfect/Good/Miss text is added.

The preview still animates the card's outer layer, while input and judgment feedback use its
inner layer. Unselected cards do not shake. Entering struggle may retain the approved whole-row
stage-change shake, but ordinary mutation never shakes the whole row.

## 6. TDD and verification

Implementation must use virtual time and fixed seeds. Tests must first fail for the current
one-beat, row-boundary reveal behavior, then prove:

1. generated world-slice profiles use lake 30 BPM, river 50 BPM, and 10/25-second base min/max thresholds;
2. scene/runtime profiles and submission tables describe the same values;
3. Perfect still reduces only the effective minimum, while Good/Miss leave it unchanged;
4. stamina, damage, judgment windows, and rod multipliers retain their current values;
5. for segment lengths 3, 4, 6, and 8, every selected position previews exactly two absolute
   beats before its next activation and reveals after half a beat;
6. a seeded four-card plan changing positions 1 and 3 follows the example schedule without
   collisions or dropped changes;
7. two or more replacements retain the exact FishBehavior target set and replacement types;
8. the first struggle segment still uses the waiting pattern unchanged;
9. terminal transitions cancel unused schedules, and pause/resume preserves targets and aligned
   beat identity;
10. presentation shakes only scheduled real card roots, reveals each new symbol once, and keeps
    current-card hit feedback active;
11. Task 3's schedule-lifecycle gate (`81/81` tests, `2071` assertions) and Task 4's presentation gate (`55/55` tests, `623` assertions) remain green; after final review regressions for cross-generation previews and terminal-boundary delivery, the fresh full gate passed with Godot `4.7.stable.official.5b4e0cb0f`, GUT `9.7.1`, `28` scripts, `274/274` tests, and `4226` assertions.

Manual verification must cover both endpoint BPMs, the perceived base `10/25` threshold plus
effective-minimum/segment-boundary bite behavior, readability of one and multiple changes, and
whether half-beat shake plus one-and-a-half-beat reading time feels sufficient. Headless tests do
not prove perceived tempo, animation readability, or whether the attempt now feels long enough.
Manual tuning may adjust motion amplitude but must not silently shorten the two-beat logical notice.

## 7. Out of scope

- New music, additional rhythm card types, or judgment text.
- Changes to fish stamina, player stamina, damage, integrity, rewards, economy, or inventory.
- Dynamic difficulty adjustment based on live player performance.
- New fish species or personality axes.
- Weather changes during an attempt.
- Final animation art, final audio assets, or platform export certification.

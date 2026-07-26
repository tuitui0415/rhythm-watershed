# Demo Multi-Tap Count Judgment Design

**Date:** 2026-07-24
**Status:** Implemented and automation-verified; manual B1 versus policy A playtest pending
**Scope:** Demo double/triple judgment only

## 1. Purpose and authority

This specification temporarily replaces the double/triple subdivision-hit judgment in:

- `2026-07-22-rhythm-core-design.md`;
- `2026-07-23-rhythm-input-feel-optimization-design.md`;
- the matching double/triple rows in submission documents.

It does not replace their tap, rest, hold, lifecycle, input-edge, feedback, or timing-grid rules.
The player selected this simpler Demo policy after finding fixed-window subdivision hits too
difficult. It is intentionally reversible: manual playtesting may later replace it with the
previously discussed first-hit-plus-interval policy without changing card content or flow.

## 2. Approved player rule

Every card still occupies exactly one environment-derived beat.

For `double` and `triple`:

1. The first fresh press remains aligned to the card's beat start.
2. First-press deviation alone determines the successful card grade:
   - absolute deviation `<= 70_000us`: Perfect;
   - absolute deviation `<= 140_000us`: Good;
   - later than the Good window: Miss;
   - a press earlier than the open Good window remains ignored.
3. After a valid first press, later fresh presses are count-only:
   - `double` needs one additional press;
   - `triple` needs two additional presses.
4. These later presses may occur at any time strictly before the card's one-beat end. They have no
   subdivision target and do not add an independent grade.
5. Reaching the required count completes the card immediately with the first-press grade.
6. If the required count is incomplete when the beat ends, the card completes as Miss with the
   existing `missing_press` failure reason.
7. Release only re-arms the key. A held key, duplicate press without an intervening release, and OS
   keyboard echo never increase the count.
8. Once the card completes, later presses cannot downgrade it. Existing early-input protection
   prevents them from pre-hitting the following card.

The same symbol uses this rule in casting, waiting, struggle, and reeling. Tap, rest, and hold retain
their current behavior.

## 3. Architecture and reversibility

The rhythm domain remains the sole judgment owner. Scene, presentation, audio, fishing flow,
stamina, damage, rewards, inventory, and `CatchResult` do not inspect or reproduce this rule.

The implementation must isolate the double/triple completion policy behind a small rhythm-domain
boundary rather than spreading card-type branches into fishing phases. Its observable inputs are:

- card type;
- card start/end timestamps;
- first-press grade and deviation;
- fresh-press count.

Its observable output is the existing card result and hit-feedback shape. No Resource, card ID,
scene hierarchy, or event contract changes are required. A later switch to interval-sensitive
policy A must therefore be confined to the rhythm-domain policy and its tests.

## 4. Feedback and presentation

The attention target remains the active rhythm card. The next action is communicated by the
existing double/triple symbol and per-press hit response:

- first valid press stores its grade internally and produces the existing valid hit response;
- each later counted press produces the existing valid hit response;
- the final required press produces the existing card confirmation and advances the yellow cursor;
- an incomplete count confirms Miss only when the card beat expires.

Physical input audio remains presentation-only. Each real press routed to the current rhythm owner
uses the existing `input_kick`; release and keyboard echo remain silent. Audio does not reveal
whether judgment counted the press. No Perfect/Good/Miss text is added, and no scene or `.tscn`
modification belongs to this change.

## 5. Edge cases

- A first press outside the late Good boundary cannot be rescued by rapid extra presses.
- A first press before the early Good boundary remains ignored and does not start the count.
- A release without a prior accepted press contributes nothing.
- Multiple press events while the key is already down contribute nothing.
- The exact card-end boundary belongs to expiration/next-card processing, not the previous
  double/triple count.
- Large virtual-time advances must produce the same result as frame-by-frame advances.
- Pause/resume shifts external time through the existing mapping and must not alter the stored
  count or first-press grade.

## 6. TDD and verification

Before production changes, focused tests must fail against the current subdivision-target rule and
then prove:

1. a Perfect first press plus rapid re-armed presses completes double/triple as Perfect;
2. a Good first press plus the required count completes with that Good grade;
3. later presses no longer require half-beat or third-beat timestamps;
4. incomplete count misses at card end;
5. early/late first-press behavior remains unchanged;
6. duplicate press, held key, release-only input, and keyboard echo do not add count;
7. exact-boundary and large-advance behavior are deterministic;
8. tap, rest, hold, lifecycle, cast, waiting, struggle, and reeling regressions remain green.

Tests use virtual microsecond time. Full project verification is required at the phase gate.
Manual playtesting must compare double/triple readability and accidental-spam risk at lake `30 BPM`
and river `50 BPM`. Automated tests cannot decide whether Demo policy B1 feels better than the
possible interval-sensitive policy A.

## 7. Unchanged scope

This change does not alter:

- one-card/one-beat duration;
- world-beat continuity or BPM;
- Perfect/Good first-hit window values;
- card generation, mutation, or telegraph schedules;
- rods, fish behavior, stamina, damage, economy, rewards, or save data;
- input action mapping, input audio assets, scene files, or `project.godot`.

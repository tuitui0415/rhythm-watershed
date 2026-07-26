# AGENTS.md

## Authority

- Gameplay source of truth: `docs/superpowers/specs/2026-07-21-modular-rhythm-fishing-design.md`.
- Boat fishing flow detail: `docs/superpowers/specs/2026-07-22-boat-fishing-flow-design.md`; it refines the gameplay source of truth without replacing its overall scope.
- Playable rhythm presentation detail: `docs/superpowers/specs/2026-07-22-playable-rhythm-presentation-design.md`; it refines attempt-wide beat continuity, card presentation, audio guidance, manual-play routes, and scene-authoring collaboration.
- Card-change preview detail: `docs/superpowers/specs/2026-07-23-card-change-preview-shake-design.md`; it is refined by the pacing/telegraph specification below.
- Rhythm pacing and safe card telegraph detail: `docs/superpowers/specs/2026-07-23-rhythm-pacing-and-safe-card-telegraph-design.md`; after manual playtesting it sets lake `30` BPM, river `50` BPM, shared `10/25` second base min/max thresholds, and the per-card two-beat preview/half-beat reveal contract.
- World-slice polish detail: `docs/superpowers/specs/2026-07-23-world-slice-visual-control-polish-design.md`; it fixes player-view steering, cast-landed float/line visibility, rod return motion, 65% hands, and transparent card depth without changing fishing rules.
- Rhythm input feel detail: `docs/superpowers/specs/2026-07-23-rhythm-input-feel-optimization-design.md`; it refines press-only short cards, held-state long cards, symmetric hit windows, and cast first-hit snapping without changing gameplay outcomes.
- Demo multi-tap detail: `docs/superpowers/specs/2026-07-24-demo-multitap-count-judgment-design.md`; it temporarily replaces double/triple subdivision judgment with first-hit grading plus count-only follow-ups inside the same one-beat card.
- Rhythm input audio detail: `docs/superpowers/specs/2026-07-23-rhythm-input-audio-design.md`; it refines presentation-only physical input cues, quarter-beat hold cadence, silence rules, and Inspector-tunable fallback streams without changing gameplay outcomes.
- Modular first-person slice detail: `docs/superpowers/specs/2026-07-22-modular-first-person-fishing-slice-design.md`; it refines sailing environment blending, attempt snapshots, unified input ownership, the single tension meter, and the safe scene generator.
- Dock strategy layer detail: `docs/superpowers/specs/2026-07-24-dock-strategy-layer-design.md`; it overrides the old mandatory tutorial, warehouse practice, cross-restart persistence, and shore-loop assumptions with a session-only dock/map/warehouse/shop/canoe strategy loop and four replaceable fish models.
- Minimal dock hub scene detail: `docs/superpowers/specs/2026-07-24-minimal-dock-hub-scene-design.md`; it defines the Phase 3A standalone editable dock hub and its local inspection views without changing the project main scene or integrating sailing or economy.
- Dock-to-fishing session loop detail: `docs/superpowers/specs/2026-07-24-dock-to-fishing-session-loop-design.md`; it defines Phase 3B boarding, fishing-world lifetime, return alignment, session retention, and direct warehouse refresh without fish-transfer animation.
- Dock mouse-ray ownership detail: `docs/superpowers/specs/2026-07-24-dock-mouse-ray-ownership-fix-design.md`; it makes overview targets, focused returns, boarding, disembarking, and rod selection own their expected physical mouse rays without changing gameplay or layout.
- Click-target safe framing detail: `docs/superpowers/specs/2026-07-25-click-target-safe-framing-design.md`; it requires every current dock mouse target to stay inside the active camera's `12%–88%` safe viewport and moves the aligned disembark marker into that frame without making display-only content interactive.
- Godot project: `fishing-flow/`; Godot 4.7 stable, Forward+, GDScript.
- Runtime content values come from Godot Resource files.

## Architecture

- Keep rhythm, environment, rod, fish, combat resolution, flow, economy, save, and presentation separated.
- Presentation consumes domain events and sends player intent; it never directly changes judgment, stamina, inventory, or rewards.
- Keep core logic independent from SceneTree where practical; Nodes own lifecycle and presentation connections.
- `WorldBeatClock` begins with sailing and never stops between sailing, casting, waiting, struggle, hooked cue, and reeling. Location changes an internal target BPM gradually while the canoe moves, but each emitted beat uses the nearest integer effective BPM; stopping freezes that integer tempo. The aligned attempt grid reuses the exact effective BPM and boundary, and never re-anchors later beats.
- Formal fishing starts from a stopped canoe in connected freshwater lake/river areas. Location plus weather creates an attempt-long environment snapshot.
- Live environment values blend only while sailing. Completing the cast freezes gameplay and visual snapshot values until caught, recalled, or escaped presentation returns to sailing; Demo weather does not change over time.
- `fishing_action` is the sole rhythm action and defaults to physical Space. Mouse is only for equipping a rod while exactly stopped; rod selection never starts fishing or enters rhythm judgment.
- Demo judgment uses symmetric fixed first-hit windows: Perfect `±70ms`, Good `±140ms`. Tap scores one fresh press. Double/triple grade their beat-aligned first fresh press, then count the remaining fresh presses strictly before the card's one-beat end; release only re-arms the key, and incomplete count misses. Hold grades its start and succeeds when still pressed at the next beat boundary; an earlier release misses.
- Input audio confirms only accepted physical rhythm-owner edges: non-holds use one `input_kick` per real press, holds use `hold_kick` immediately then every quarter beat while held; release, reset, and keyboard echo are silent. It is presentation-only and never changes judgment, stamina, inventory, rewards, or `CatchResult`.
- After the canoe is stopped for two world beats, the four-card cast spell fades in, but valid Space input may start it while hidden. A Miss resets its cursor to the first card without resetting the world beat; a complete no-Miss spell casts.
- All current Demo environments use four cards per waiting or struggle row. Waiting repeats one environment-selected card type; struggle keeps four positions and fish personality changes any subset between rows.
- Lake is `30` BPM and river is `50` BPM; both use `10/25` second base min/max thresholds. Perfect reduces only the effective minimum; seeded rolls start only after it at a segment boundary, and the post-max guarantee also resolves at the nearest complete segment boundary.
- FishBehavior keeps its seeded choice of changed count, positions, and replacement types. Each changed old card shakes two beats before that position's next activation, reveals its new symbol after half a beat, and remains stable for one and a half beats; ordinary mutation never shakes the whole row. Formal mutation-enabled environments require at least three cards, while the Demo remains at four.
- A waiting segment repeats one environment-selected card type. Before struggle begins, a complete rod-specific reel pattern may recall the line; partial matches do not.
- `CatchResult` is the only successful fishing output consumed by temporary or final warehouse implementations. Recall and escape never write rewards.

## Development

- Use TDD: failing test, confirm failure, minimal implementation, confirm pass, refactor.
- Rhythm tests use virtual time; random tests use fixed seeds; automated tests never wait for real beats.
- Do not expand the approved product scope without a new design decision.
- Do not claim completion, passing tests, or platform support without fresh evidence.
- Codex must not create or modify a `.tscn` file unless the user gives one-time, exact authorization for that specific scene task. `project.godot` also requires explicit user authorization. Inspect and preserve existing user-authored work before any authorized edit; keep subjective composition, materials, lighting, cameras, and visual tuning adjustable in the Godot editor, and state clearly what remains for the user.
- The approved editor builder creates an unsaved scene root in memory only; it does not grant authority to save, replace, or edit an existing scene.
- Scene-facing scripts must expose references, resources, and tuning values through exported properties rather than hard-coded node paths. They must provide `_get_configuration_warnings()` where editor wiring can be incomplete and clear runtime diagnostics for missing critical dependencies.
- Every scene-facing delivery must include exact user setup and verification steps. Preserve user-authored editor and scene changes; never stage them as part of an unrelated script task.
- Before critical UI work, state the attention target, next player action, anticipation animation, and confirmation feedback.

## Token Discipline

- Do not reopen approved decisions without new conflicting evidence.
- Read only task-relevant sections and files; prefer `rg`.
- Keep updates to new results, risks, and next action.
- Do not duplicate a source of truth.
- Run focused checks during work and full checks at phase gates.
- Do not use subagents unless the user explicitly requests them.
- Token savings never remove TDD, verification, configuration checks, or document reconciliation.

## Repository Hygiene

- Preserve user work and unrelated changes.
- Never commit `.godot/`, `.DS_Store`, temporary files, or `CODEX_CONTINUE.md`.
- Keep active product specifications and development guides aligned with runtime behavior.

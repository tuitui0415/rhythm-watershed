# Rhythm Input Audio Design

**Date:** 2026-07-23
**Status:** Implemented and automation-verified on 2026-07-23; manual mix and play-feel review remain pending
**Scope:** Current playable Demo input audio only

## 1. Goal

Add immediate, low-pitched drum feedback to the existing space-key rhythm input without changing judgment, stamina, integrity, rewards, the four fishing stages, or the uninterrupted world beat.

The sound confirms the player's physical action rather than its accuracy. A press may therefore sound even when it is early, late, or made during a rest card. Accuracy remains visible through the existing non-text color and motion feedback.

## 2. Approved Sound Language

The Demo uses two input cues:

1. `input_kick`: one short, low kick for every real press while a non-hold rhythm card owns input. Tap, double, and triple cards all reuse this same sound; double and triple patterns emerge from the player's repeated presses. A press during a rest card or outside a judgment window also uses this cue.
2. `hold_kick`: a separate low kick used only by hold cards. A hold press plays it immediately, then repeats it four times per current world beat while the key remains down.

Release produces no new sound. Releasing an active hold stops future `hold_kick` repetitions immediately.

Keyboard operating-system auto-repeat remains ignored and silent. It cannot create double/triple hits or hold repetitions.

## 3. Timing Contract

- Normal `input_kick` playback begins on the accepted physical press edge and does not wait for Perfect, Good, Miss, card completion, or the next frame's judgment confirmation.
- A hold begins with an immediate `hold_kick` at the physical press timestamp.
- Further hold hits use `subdivision_us = beat_duration_us / 4`, starting one subdivision after the press.
- Casting uses the stopped canoe's current integer-effective world beat duration. After casting, the fishing attempt uses the environment snapshot's shared beat duration.
- The repeating cadence follows BPM only; it never changes the rhythm grid, card deadline, grade, or fishing result.
- A large presentation-time advance may emit every due hold hit in timestamp order so virtual-time tests and frame hitches preserve the same cadence.

## 4. Input Ownership and Silence Rules

Input audio is allowed only while the fishing rhythm route owns `fishing_action`:

- stopped-canoe casting, including hidden casting before cards fade in;
- waiting, struggle, hooked/reel transitions where the existing route accepts rhythm input;
- reeling.

It remains silent while the canoe is moving, while rod selection owns the mouse, during terminal result presentation, or when the route rejects input because no rhythm owner exists.

Every physical release is still delivered to the gameplay input state. It only stops an active hold sound and never produces a release cue.

The hold repetition must also stop safely when focus-reset clears the pressed state, casting is cancelled, the flow leaves the owning attempt, a terminal result begins, or presentation is reset. This prevents a missing release edge from leaving audio stuck.

## 5. Presentation Architecture

Gameplay judgment remains unchanged and does not play sound directly.

- The input-owning controller determines the current card type immediately before routing the edge.
- It sends a presentation-only input message containing the edge, card type, monotonic timestamp, and current beat duration.
- `FishingDemoPresenter` forwards the message to `FishingAudioGuide`; it never changes domain state.
- `FishingAudioGuide` owns immediate playback, the virtual-time hold repetition schedule, stopping rules, and audio channels.
- The existing `hit` and `confirm` commands stop requesting the input cue. They continue driving card color and animation, preventing one physical press from producing a second sound after judgment.

The audio guide exposes replaceable streams and volumes through exported properties:

- `input_kick_stream`
- `hold_kick_stream`
- `input_kick_volume_db`
- `hold_kick_volume_db`

Missing streams use two programmatically generated low-frequency fallback kicks. The input cues remain louder than the ordinary metronome and quieter than hooked/catch/escape outcome cues. No background music is added.

Normal kick playback and hold-kick playback use separate channels so an ordinary input cannot accidentally stop a hold cue during error recovery. Repeated hold hits retrigger the hold channel at scheduled subdivisions.

## 6. Stable Message Shape

The presentation input message has the following fields:

```gdscript
{
    "edge": &"press" | &"release",
    "card_type": StringName,
    "timestamp_us": int,
    "beat_duration_us": int,
}
```

Invalid shapes are ignored with no playback and no gameplay mutation. Non-positive beat durations cannot start a hold repetition; the immediate hold kick may still play, then the guide stops the invalid schedule safely.

## 7. TDD and Verification

Virtual-time tests must establish RED before production changes and then prove:

1. One physical tap press produces exactly one `input_kick`; its release produces none.
2. Double and triple inputs replay the same `input_kick` once per real press.
3. A rest-card press and an out-of-window press still produce the normal kick.
4. A hold press produces an immediate `hold_kick`, then repeats at one-quarter of the supplied beat duration.
5. Hold cadence scales at two different BPM values without real-time waits.
6. Release prevents all later scheduled hold hits and creates no release cue.
7. Auto-repeat, moving-canoe input, result-state input, malformed messages, cancellation, focus reset, and presentation reset cannot leave a hold loop active.
8. Later `hit` and `confirm` presentation commands do not duplicate the press sound.
9. Assigned streams override fallbacks; fallback kicks are short, mono, 16-bit, low-frequency and cached.
10. Existing audio hierarchy, world beat, four phases, flow results, and input judgment tests remain green.

The phase gate is:

```sh
scripts/check_project.sh /Applications/Godot.app/Contents/MacOS/Godot
```

Automated tests verify event ownership, cadence, stopping, and regression safety. They do not replace manual checks of loudness, timbre, fatigue during triple/hold patterns, or lake/river mix balance.

## 8. Demo Boundary

This feature adds no audio asset pipeline, mixer menu, accessibility menu, adaptive music, surface-dependent samples, fish-specific drum kits, reverb zones, or platform export work. Those remain outside the approved Demo scope.

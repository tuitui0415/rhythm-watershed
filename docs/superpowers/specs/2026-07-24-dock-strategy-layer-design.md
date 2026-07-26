# Dock Strategy Layer Design

**Date:** 2026-07-24
**Status:** Approved; Phase 1 data/economy implemented and verified, Phases 2–3 pending
**Scope:** Demo dock hub, strategy information, session economy, and fish presentation

## 1. Authority and overrides

This specification refines the approved modular rhythm-fishing design without changing its sailing
or four-stage fishing rules. For the current Demo it overrides older requirements that called for:

- a mandatory first-run fake-fish tutorial;
- warehouse fishing practice;
- persistence across application restarts;
- a shore hub whose detailed spatial interaction was still undefined;
- selling fish from the warehouse rather than through the shop.

The tutorial and fake fish are now optional future work and may remain undeveloped. The warehouse
is collection display only. All progress exists only for the current process and resets on a new
application launch.

## 2. Player-facing strategy loop

The game starts at one continuous 3D dock hub. The player uses the mouse to choose the physical map,
warehouse, shop, or canoe. The intended loop is:

> inspect map → consult discovered fish in warehouse → compare rod multipliers in shop → board and
> choose a fishing area → catch and reveal a fish → return to dock → inspect or sell the catch →
> buy a rod → fish again with a targeted advantage

The three strategy surfaces have separate responsibilities:

- The map answers: “Which fish is most common in this area?”
- The warehouse answers: “Which cards does this discovered fish tend to create?”
- The shop answers: “Which rod multiplies damage against those card types?”

Rod choice does not change fish generation, bite chance, weight, sale price, input judgment, or
environment. It changes only existing specialist-card struggle damage.

## 3. Dock hub and navigation

The dock, map, warehouse, shop, and moored canoe occupy one 3D scene. Selecting an object moves the
camera smoothly to a prepared view of that area instead of loading a menu or showing a full-screen
overlay.

Each focused area has its own visible physical return object:

- map: the wooden path back toward the dock;
- warehouse: its exit or curtain;
- shop: its doorway facing the dock;
- canoe: the boarding or disembarking gangplank.

There is no requirement for a distant central return marker to remain visible. Each prepared camera
composition keeps its local return object inside a safe viewport region. Hovering it produces a
small highlight or motion. `Esc` is a non-prominent fallback that returns to the dock overview and
prevents a player from becoming trapped.

### 3.1 Boarding and disembarking

Boarding and disembarking remain first-person. They use short scripted camera paths rather than a
character model, walking controller, third-person shot, or abrupt teleport.

Docking is allowed only when no formal fishing attempt is active:

1. entering the dock zone gradually removes sailing control;
2. the canoe follows a short alignment path, slows, rotates, and touches the dock;
3. the camera keeps the bow as a spatial reference while turning toward the dock;
4. hands and rod return to rest, with a small impact motion and sound;
5. the gangplank rotates into view and becomes clickable only after alignment;
6. clicking it moves the camera through two or three fixed transforms onto the dock;
7. the dock overview becomes interactive only when the transition completes.

Boarding uses the reverse sequence. Entering the dock zone never aborts an active fishing attempt.
Approaching the dock does not automatically disembark the player.

### 3.2 World beat lifecycle

The dock is a strategy preparation space and has no running world beat. Boarding starts a new world
beat clock on a complete beat. Sailing, casting, waiting, struggle, hooked cue, and reeling retain
their existing continuous-beat contract. Disembarking stops that clock; the next boarding starts a
new one.

## 4. Strategy information

### 4.1 Map

The dock map is read-only and never teleports the player. For each formal area it displays only the
fish with the highest configured `fish_weights` value:

- sunny lake: crucian carp;
- storm river: snakehead.

Before that species is discovered in the current run, the marker is a silhouette. After discovery,
it becomes the fish's colored icon or model-derived portrait. Other possible fish and exact
probabilities remain hidden.

The displayed most-common fish is derived from the same environment weights used by generation;
it is not duplicated as an independent factual field. Current Demo environment validation requires
one unique highest weight. A tied highest weight is a configuration error rather than an
order-dependent map result.

### 4.2 Warehouse

The warehouse is collection display only. It does not sell fish, teach the game, or start fishing
practice.

Each discovered species has one display position containing:

- one representative fish model;
- current owned count as `×N`;
- one or two preferred rhythm-card icons.

The model represents the species, not every owned individual. If its count reaches zero, the model
and preference remain visible in a subdued discovered state for the rest of the current run.

Preference icons express a probability tendency, never an exclusive card list. They are derived
from the fish's dominant temperament pool and actual behavior configuration rather than copied into
an unrelated description table.

### 4.3 Shop

The shop reads the same in-memory inventory; the player does not physically carry fish from the
warehouse.

The transaction counter creates one selectable record for every owned fish individual. Each record
shows species, weight, and that individual's sale price. Selecting a record does not sell it.
Clicking the physical till bell or coin tray confirms sale of exactly the selected individual.
Every confirmation sells one fish.

The rod rack displays for each rod:

- the physical rod;
- specialist-card icons;
- one shared specialist damage multiplier;
- price;
- owned state.

Buying unlocks the rod but does not equip it. An owned rod appears on the canoe's physical rod rack
and is equipped there with the existing stopped-canoe mouse interaction.

## 5. Demo content and counter relationships

| Fish | Personality and mutation tendency | Warehouse icons | Practical counter |
| --- | --- | --- | --- |
| Crucian carp | stable, gentle; few changes | rest, tap | steady rod benefits on tap |
| Catfish | stable, aggressive; regular pressure insertions | hold, double | each rod counters part of its pool |
| Stream trout | volatile, gentle; frequent simple changes | tap, rest | steady rod benefits on tap |
| Snakehead | volatile, aggressive; frequent dense inputs | double, triple | responsive rod counters both |

The icons above indicate dominant tendencies. Stability still determines how many cards change;
temperament and the configured card pools still determine replacements.

The existing Demo rod rules remain:

| Rod | Specialist cards | Specialist damage multiplier |
| --- | --- | --- |
| Steady rod | tap, hold | `×1.35` |
| Responsive rod | double, triple | `×1.55` |

Non-specialist successful cards continue to deal `×1.0` base damage. No rod imposes a penalty on
other card types.

## 6. Fish models

The four species each receive one independent, replaceable rounded low-poly 3D model:

- crucian carp: tall rounded body, small mouth, gold-silver palette;
- catfish: broad flat head, long body, visible barbels;
- stream trout: tapered body, forked tail, spot pattern;
- snakehead: robust elongated body, large mouth, dark bands.

The common style uses soft volumes, moderate eye exaggeration, simple materials, and a readable
silhouette without toy-like extreme proportions. Individual size is represented by uniform model
scale in the Demo; weight does not generate a separate mesh deformation.

Models are referenced through a fish presentation catalog keyed by `fish_id`. Logic does not depend
on model nodes or paths. This permits later replacement of one species without changing inventory,
behavior, map, warehouse, or fishing rules.

During struggle the fish remains an identity-neutral underwater shadow. The full species model
appears only after the fish leaves the water. That reveal unlocks its current-run map and warehouse
presentation.

If a model reference is missing, presentation uses a fish silhouette and emits one actionable
configuration diagnostic without blocking other species.

## 7. Session data and transactions

No data is written to disk. A new application process starts with the initial rod, zero coins, no
fish, and no discoveries.

The in-memory session owns:

- `discovered_fish_ids`;
- `inventory_fish`, retaining every individual's `CatchResult` data and a session-unique ID;
- `coins`;
- `owned_rod_ids`.

A successful `CatchResult` is the only source of a new fish individual. Recall and escape do not
change session progress.

Warehouse projection groups individuals by `fish_id`. Shop projection preserves individuals so the
player chooses the exact weight and sale price to sell. Selling removes that unique individual,
adds its sale price to coins, and never removes discovery. Purchasing validates price and ownership,
deducts coins once, and adds the rod once.

Transactions are atomic:

- a missing or stale selected fish changes nothing;
- insufficient coins change nothing and shake/dim the price feedback;
- an already owned rod changes nothing and retains its owned tag;
- camera movement, backing out, or changing selection never confirms a transaction.

## 8. Presentation and transition budget

All strategy information is world-space and attached to physical scene objects. Text is limited to
names when necessary, `×N`, weights, prices, and multipliers. Card meanings use the existing rhythm
symbols.

Animation is intentionally small but never absent:

- hover: outline, small scale, sway, or material pulse;
- attention target: map paper, bubbles, rod movement, or canoe bob;
- camera transition: one shared controller with start, optional midpoint, and end transforms;
- confirmation: coin drop, record removal, owned tag, model reveal, or gangplank motion;
- failure: localized shake or dimming without a text-heavy modal.

Ordinary area transitions target roughly `0.4–0.8s`; boarding and disembarking target
`0.8–1.2s`. Values are Inspector-tunable. A transition ignores repeat clicks and restores input only
after reaching its end. The primary goal is that the required object enters a safe view, not a
complex cinematic.

## 9. Architecture

- `DockHubController`: overview/map/warehouse/shop/boarding/docking state and intent routing.
- `CameraTransitionController`: reusable fixed-point camera interpolation and transition lock.
- `SessionProgressStore`: current-run discoveries, individuals, coins, and owned rods.
- `ShopTransactionService`: pure validated sale and purchase operations.
- `WarehousePresenter`: grouped species/count/preference projection.
- `MapPresenter`: highest-weight fish projection and discovery silhouette.
- `FishPresentationCatalog`: model, icon, scale, and display parameters keyed by fish ID.

Presentation reads immutable snapshots and emits player intent. It never changes fishing judgment,
fish behavior, stamina, inventory, coins, or ownership directly. Session services consume
`CatchResult` and validated transaction intents.

Scene-facing scripts expose node references and tuning through exported properties, produce editor
configuration warnings for incomplete wiring, and avoid hard-coded scene paths. No `.tscn` or
`project.godot` edit is authorized by this design approval; each concrete scene task still requires
one-time exact user authorization.

## 10. Testing and delivery phases

### Phase 1: strategy data and economy

- four fish definitions and two environment weight sets;
- current-run store and projections;
- exact-individual sale and rod purchase;
- `CatchResult` ingestion;
- map, preference, and multiplier truth-source tests.

### Phase 2: models and reusable presentation

- four replaceable low-poly assets;
- fish presentation catalog and reveal fallback;
- reusable world-space information, hover, confirmation, and camera-transition scripts;
- configuration tests without editing the main scene where practical.

### Phase 3: authorized dock integration

- dock overview, map, warehouse, shop, and mooring composition;
- boarding, docking, gangplank, local return objects, and beat lifecycle;
- integration with the existing sailing/fishing slice;
- manual camera, model, readability, and timing adjustment.

Automated tests use pure data, fixed seeds, virtual time, and deterministic transitions. They verify:

- catch ingestion, discovery, grouping, and zero-count discovered state;
- selling only the chosen individual and exact price;
- purchase success, insufficient funds, and duplicate ownership;
- environment-derived most-common fish;
- preference icons matching behavior configuration;
- model fallback and single diagnostics;
- transition locking, endpoints, return availability, and beat start/stop ownership;
- unchanged fishing-core regression behavior.

Manual testing owns model quality, camera comfort, world-space readability, transition stiffness,
and whether the strategy choice is understandable without excessive text.

## 11. Demo completion criteria

In one application run the player can:

1. start at the dock and inspect map, warehouse, and shop;
2. board and complete the existing fishing flow in lake or river;
3. see the correct revealed fish model, weight, and price;
4. sail back, dock, click the gangplank, and return to the hub;
5. see species model, count, and preference cards in the warehouse;
6. choose and sell one exact fish individual in the shop;
7. buy the responsive rod and find it on the canoe rack;
8. equip it and receive its displayed specialist multiplier during struggle;
9. close and relaunch the game to observe the intentional full reset.

## 12. Explicitly out of scope

- mandatory tutorial, fake fish, and warehouse fishing practice;
- persistence across application restarts;
- exact probability or complete fish lists on the map;
- bait, skills, rarity progression, large content sets, or a complex shop;
- player character models, skeletal walking, navigation, or elaborate cinematics;
- background music, score, Perfect/Good/Miss text, or a grading screen;
- changes to the approved rhythm judgment, four-stage fishing flow, mutation telegraph, or
  `CatchResult` success boundary.

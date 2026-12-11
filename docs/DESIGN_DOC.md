# Open Lane — Technical Design Document

**Engine Version:** Godot 4.7.2 stable (`4.7.2.stable.official.ed1daf0bf`)  
**Renderer:** Compatibility (`gl_compatibility` on desktop and mobile)  
**Physics Engine:** Jolt Physics (Godot 4.7 default 3D backend)  
**Language Standard:** Strict-typed GDScript (`debug/gdscript/warnings/untyped_declaration=2`), explicit types on all variables, parameters, return values, typed `Array[T]`, and typed `Dictionary[K, V]`. Zero external addons or plugins.  
**Asset Policy:** 100% procedural/code-generated (`SurfaceTool`/`ArrayMesh` geometry, rigs/skeletons, venues, custom `.gdshader` materials, procedural textures, UI graphics, 5x7 bitmap glyph quad meshes, synthesized `AudioStreamWAV` audio). **Animation-Data Exception Only:** Baked `.tres` animation clip resources under `resources/animations/mocap/` retargeted offline from royalty-free commercial mocap sources (kept outside Git in `raw_mocap/`) are permitted. Zero raw `.fbx`, `.glb`, `.obj`, `.png`, `.jpg`, `.ttf`, `.otf`, `.wav`, `.ogg`, or `.mp3` files may exist in tracked `res://` directories.  
**Narrative Source of Truth:** `docs/open_lane_narrative_bible.pdf` (38 pages; protagonist fixed nickname `"Key"`, hometown West Dayton, Ohio; 6 real USA high schools, 12 real NCAA D1 programs, all 30 real NBA franchises, 40 fictional NPCs, 16 Key Games, 12 Side Quests, 6 Sponsors, 60 Social Posts, 10 Cutscene Shot Lists, 4 Endings).

---

## 1. Folder Architecture

```text
open-lane/
├── project.godot                     # Godot 4.7.2 project config (gl_compatibility, strict typing, input map)
├── AGENTS.md                         # Non-negotiable project guardrails
├── docs/
│   ├── open_lane_narrative_bible.pdf # Sole narrative & schema specification (tracked via Git LFS)
│   └── DESIGN_DOC.md                 # Master technical architecture & phase plan (this document)
├── resources/                        # Procedural/authored .tres data packs (populated Phase 1+)
│   ├── palettes/                     # VenuePaletteData presets (DRIVEWAY..PRO_ARENA)
│   ├── rigs/                         # BodyTypeData presets
│   ├── animations/mocap/             # Baked .tres retargeted mocap clips (Animation-Data Exception Only)
│   ├── teams/                        # 48 TeamData records (6 HS, 12 NCAA, 30 NBA)
│   ├── players/                      # 40 NPC PlayerData records + MyPLAYER archetype templates
│   ├── narrative/                    # KeyGameData (KG_01..16), StoryNodeData, ChoiceData, cutscenes
│   └── config/                       # TeammateGradeConfig & tuning Resources
├── scenes/
│   ├── main.tscn                     # Dual-resolution boot shell (960x540 SubViewport + native CanvasLayer)
│   ├── venues/                       # Runnable venue test & runtime assembly scenes (Phase 1+)
│   ├── characters/                   # Procedural rig preview & MyPLAYER Builder scenes (Phase 2+)
│   ├── gameplay/                     # 3v3 half-court match scene (Phase 3+)
│   └── ui/                           # Native-res HUD, phone feed, dialogue, career hub scenes (Phase 4+)
├── scripts/
│   ├── core/                         # Boot shell, EventBus, CareerState, SaveSystem, deterministic RNG
│   ├── data/                         # Strict-typed Resource schemas (1:1 Data Appendix + engine configs)
│   │   ├── player_data.gd            # class_name PlayerData
│   │   ├── team_data.gd              # class_name TeamData
│   │   ├── key_game_data.gd          # class_name KeyGameData
│   │   ├── story_node_data.gd        # class_name StoryNodeData
│   │   ├── choice_data.gd            # class_name ChoiceData
│   │   ├── body_type_data.gd         # class_name BodyTypeData
│   │   ├── venue_palette_data.gd     # class_name VenuePaletteData
│   │   └── teammate_grade_config.gd  # class_name TeammateGradeConfig
│   ├── rendering/                    # Modular venue builder, props, MultiMesh crowd, 5x7 glyph mesh builder
│   ├── rig/                          # 17-joint procedural rig builder, hair/accessories, hybrid mocap/IK animator
│   ├── gameplay/                     # Fixed-timestep 3v3 sim, shot solver, AI, camera, touch/gamepad input
│   ├── career/                       # Calendar, draft stock, Coach Trust, choice evaluator, ending resolver
│   ├── audio/                        # Procedural AudioStreamWAV synthesizer (blips, SFX, crowd, synth intros)
│   └── ui/                           # Native-res HUD, PerfDebugHud, MyPLAYER UI, phone feed, dialogue box
├── shaders/                          # Custom GL Compatibility shaders (3-step toon, 2px outline, 32-step posterize)
└── tests/                            # Headless Godot CLI verification scripts (one per phase gate)
    └── test_phase0_bootstrap.gd
```

---

## 2. Autoload & Event-Bus Design

To avoid god-object managers and circular references, autoloads are strictly capped at **4 lightweight singletons**, introduced only in the phase where concrete callers require them:

| Autoload | Script Path | Phase Introduced | Responsibility |
| :--- | :--- | :---: | :--- |
| `EventBus` | `res://scripts/core/event_bus.gd` | Phase 1 | Decoupled typed signal hub connecting gameplay, crowd, audio, HUD, and narrative systems without hard node paths. |
| `CareerState` | `res://scripts/core/career_state.gd` | Phase 4 | Authoritative runtime career state (`myplayer: PlayerData`, `draft_stock`, `chemistry`, `sponsor_rep`, `coach_trust`, `relationships: Dictionary[StringName, int]`, `permanent_flags: PackedStringArray`, deterministic `RandomNumberGenerator` seed). |
| `AudioSynth` | `res://scripts/audio/audio_synth.gd` | Phase 4 | Pre-baked procedural `AudioStreamWAV` cache and pooled `AudioStreamPlayer` bank (dialogue pitch blips, swish/rim/bounce/horn SFX, crowd swell, PulseGear synth intros). |
| `SaveSystem` | `res://scripts/core/save_system.gd` | Phase 6 | Versioned JSON/Config serialization of `CareerState` with boundary validation and corruption guards. |

### Event-Bus Signal Domains (Planned Contracts)

- **Match & Gameplay:** `shot_released(shooter_id: StringName, quality: float, contest: float)`, `basket_scored(team_idx: int, points: int, result_tag: StringName)`, `on_fire_changed(player_id: StringName, active: bool)`, `possession_changed(offense_team_idx: int)`, `clock_tick(half: int, game_clock_sec: float, shot_clock_sec: float)`, `match_ended(result: Dictionary)`.
- **Crowd & Presentation:** `crowd_reaction_requested(state: int, intensity: float)` (`IDLE = 0`, `CHEER = 1`, `GROAN = 2`), `camera_focus_requested(target_pos: Vector3, fov: float, duration_sec: float)`, `venue_palette_applied(preset_id: StringName, team_accent: Color)`.
- **Narrative & Career:** `story_node_requested(node_id: StringName)`, `choice_committed(choice_id: StringName)`, `social_post_queued(post_id: StringName)`, `coach_trust_changed(new_trust: int, new_tier: int)`, `teammate_grade_updated(grade_label: String, raw_score: float)`.
- **Diagnostics:** `debug_hud_toggled(visible: bool)`.

### Engineering Invariants

1. **Push control flow up, push data flow down:** Leaf builders (`VenueBuilder`, `RigBuilder`, `ShotSolver`, `TeammateGradeConfig`) are pure functions over typed `Resource` inputs and injectable `RandomNumberGenerator` instances.
2. **Fixed-timestep simulation:** All 3v3 gameplay, shot timing windows, shot clock, and ball trajectories step deterministically inside `_physics_process(delta)` with explicit delta clamping (`MAX_SIM_DELTA = 0.05s`).
3. **Zero-allocation frame loop:** Crowd `MultiMeshInstance3D` transforms, shot arc scratch points, and HUD text updates are pre-allocated or throttled (`0.25s` for telemetry) so hot loops never thrash heap allocations.

---

## 3. Dual-Resolution Rendering Pipeline

The 3D world renders to an offscreen `960x540` `SubViewport` with nearest-neighbor scaling for crisp low-poly readability on mid-range Android GPUs, while all menus, HUD gauges, shot meters, dialogue boxes, and phone feeds render on a separate native-resolution `CanvasLayer`.

```text
+-------------------------------------------------------------------------------+
| Main (Node — scripts/core/main_shell.gd)                                      |
|                                                                               |
|  [A] 3D WORLD PIPELINE (Locked 960 x 540, GL Compatibility, NO MSAA/TAA)      |
|  +-------------------------------------------------------------------------+  |
|  | WorldSubViewport (SubViewport, size = 960x540, own_world_3d = true)     |  |
|  |   ├── WorldEnvironment (NO bloom/glow; flat ambient from VenuePalette)  |  |
|  |   ├── DirectionalLight3D [Key]  (energy = 1.6, hard shadows)            |  |
|  |   ├── DirectionalLight3D [Fill] (energy = 0.5, no shadows)              |  |
|  |   ├── Fixture Lights <= 4       (subtle flicker ONLY on DRIVEWAY/PARK)  |  |
|  |   ├── VenueRoot                 (merged static ArrayMesh zones + props) |  |
|  |   ├── CrowdMultiMesh            (MultiMeshInstance3D, >=8 bodies x 12)  |  |
|  |   ├── PlayerRigs (6x)           (17-joint Node3D rigs + 5x7 glyph mesh) |  |
|  |   └── BroadcastCamera           (FOV 55 default, ~9m follow, pull-in)   |  |
|  |                                                                         |  |
|  |   Surface Materials:                                                    |  |
|  |     Pass 1: Flat-shaded low-poly custom 3-step toon shader (court max)  |  |
|  |     Pass 2: Next-pass 2px near-black inverted-hull outline shader       |  |
|  +-----------------------------------+-------------------------------------+  |
|                                      | ViewportTexture (960x540)              |
|                                      v                                        |
|  [B] PIXEL-SHARP COMPOSITOR (CanvasLayer, layer = 0)                          |
|  +-------------------------------------------------------------------------+  |
|  | LetterboxBg (ColorRect — dark neutral matte behind non-16:9 margins)    |  |
|  | WorldDisplay (TextureRect, TEXTURE_FILTER_NEAREST)                      |  |
|  |   • Integer-ish aspect-locked scaling (exact 2x @ 1080p, 3x @ 1620p)    |  |
|  |   • Optional 32-step/channel posterize ShaderMaterial (preserves team   |  |
|  |     accent colors; disabled or subtle toggle, zero bloom)               |  |
|  +-----------------------------------+-------------------------------------+  |
|                                      | Composited underneath                  |
|                                      v                                        |
|  [C] NATIVE-RESOLUTION UI LAYER (CanvasLayer, layer = 10)                     |
|  +-------------------------------------------------------------------------+  |
|  | HudRoot (Control — crisp native window/device pixels)                   |  |
|  |   • Gameplay HUD (scoreboard, 12s shot clock, shot meter, grade badge)  |  |
|  |   • Touch Controls (left analog stick + SHOOT/PASS/CROSS-STEAL/STEP)    |  |
|  |   • Dialogue Box (<= 18 words), Choice Buttons (<= 8 words), Phone UI   |  |
|  |   • PerfDebugHud (F3 / Gamepad Back / Corner Touch Pill toggle)         |  |
|  +-------------------------------------------------------------------------+  |
+-------------------------------------------------------------------------------+
```

### Scale & Visual Invariants

- **Court Dimensions:** Half-court `15.0m x 14.0m`, rim height `3.05m`, 3-point arc radius `6.75m`.
- **Character Proportions:** Base player height `1.90m` (varying `1.75m–2.18m`), `1.16x` athletic stylized head scale, wingspan delta `-6..+6 in` visibly scaling arm joint lengths.
- **Lighting Hierarchy:** Court playing surface is always the brightest element. Strictly `<= 6` lights per surface (`1` directional key @ `1.6` + `1` fill @ `0.5` + `<= 4` venue fixture lights). No full-screen dark overlays except broadcast intro fade-up (`<= 1.5s`).
- **Palette Slot `[4]` Override:** Team `accent_color` dynamically overrides `VenuePaletteData` slot `[4]` on jerseys, court baselines/paint accents, hanging banners, and HUD accents.

---

## 4. Performance Budget Tracking Plan

**Hardware Target:** Mid-range Android smartphone (landscape orientation), sustained **60 fps** (`<= 16.67ms` frame budget).

| Metric | Hard Ceiling | Warning Threshold (85%) | Enforcement Mechanism |
| :--- | :---: | :---: | :--- |
| Frame Time | `16.67 ms` (60 fps) | `14.17 ms` | Live `PerfDebugHud` + frame pacing checks |
| Visible Triangles | `120,000` | `102,000` | `RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME` + headless mesh triangle sums |
| Draw Calls | `150` | `128` | `RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME` + zone mesh merging + `MultiMeshInstance3D` |
| Active Lights / Surface | `6` | `6` | `VenuePaletteData.validate()` + venue builder assertion (`key + fill + fixtures <= 6`) |
| Fixture Lights / Venue | `4` | `4` | `VenuePaletteData.validate()` hard cap |
| 3D Render Resolution | `960 x 540` | Exact | `MainShell` locks `WorldSubViewport.size = Vector2i(960, 540)` on boot & resize |
| Crowd Draw Calls | `<= 12` | `<= 12` | `MultiMeshInstance3D` batching (`>= 8` procedural body variants x `12` palette swatches) |

### Automated Budget Verification Per Phase

1. **Runtime Telemetry (`PerfDebugHud`):** Live overlay in `scenes/main.tscn` toggled via `F3`, Gamepad `Back`/`Select`, or the touch-accessible corner `DBG` button. Samples `Engine.get_frames_per_second()`, `RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME`, and `RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME` on a `0.25s` timer and flags any budget overrun using the palette warning color (`#c0392b` / `#d6342c`).
2. **Headless CLI Gates (`tests/test_phaseN_*.gd`):** Executed via `Godot_v4.7.2-stable_win64_console.exe --headless --script res://tests/...`. Every phase script verifies zero GDScript compile/type warnings, valid Resource invariants, and deterministic geometry/light-count budget compliance before advancing.

---

## 5. Core Data Schema Alignment (Narrative Bible Section 14)

All 5 canonical schemas from `docs/open_lane_narrative_bible.pdf` Section 14 are implemented 1:1 in `scripts/data/`, alongside 3 procedural engine configuration Resources:

1. `PlayerData` (`scripts/data/player_data.gd`) — 16 canonical fields (`player_id`, `display_name`, `nickname`, `position`, `jersey_number`, `height_m`, `weight_lbs`, `wingspan_delta_in`, `body_type`, `skin_swatch_idx`, `hair_style_id`, `accessories`, `ratings`, `verbal_tic`, `blip_pitch_hz`, `relationship`) plus MyPLAYER Builder extensions (`handedness`, `archetype_id`, `build_name`, `rating_caps`, `head_scale`).
2. `TeamData` (`scripts/data/team_data.gd`) — 10 canonical fields (`team_id`, `team_name`, `city`, `league_tier`, `venue_preset`, `primary_color`, `accent_color`, `playstyle_tag`, `roster_ids`, `rivalry_hook`) plus presentation mascot metadata.
3. `KeyGameData` (`scripts/data/key_game_data.gd`) — 13 canonical fields (`key_game_id`, `act_index`, `title`, `opponent_team_id`, `rival_npc_id`, `rule_twist_id`, `win_condition`, `pre_node_id`, `mid_node_id`, `post_node_id`, `choice_ids`, `loss_branch_node_id`, `reward_perk_id`).
4. `StoryNodeData` (`scripts/data/story_node_data.gd`) — 8 canonical fields (`node_id`, `cutscene_shot_id`, `speaker_id`, `line_text`, `gesture_anim`, `next_node_id`, `choice_ids`, `post_feed_id`) with strict `<= 18`-word enforcement and `{ROLE_NOUN}` / `{SIGNATURE_TAG}` / `[LAST_NAME]` token expansion.
5. `ChoiceData` (`scripts/data/choice_data.gd`) — 10 canonical fields (`choice_id`, `label_text`, `draft_stock_delta`, `chemistry_delta`, `sponsor_rep_delta`, `coach_trust_delta`, `npc_rel_deltas`, `set_flags`, `target_node_id`, `triggered_post_id`) with strict `<= 8`-word phone-safe button enforcement.
6. `BodyTypeData` (`scripts/data/body_type_data.gd`) — 17-joint rig proportion template (`SLIM`, `AVG`, `HEAVY`), `1.16x` athletic head scale, wingspan arm-scaling helper, and 10-swatch skin palette (`S1`–`S10`).
7. `VenuePaletteData` (`scripts/data/venue_palette_data.gd`) — Exact 6-slot color arrays for `DRIVEWAY`, `PARK`, `SCHOOL_GYM`, `COLLEGE_ARENA`, and `PRO_ARENA`, team slot-`[4]` override helper, and light/flicker invariants.
8. `TeammateGradeConfig` (`scripts/data/teammate_grade_config.gd`) — Configurable weighted grade formula, minute normalization, `A+`–`F` bands, Skill Point table (`3` down to `0`), and Coach Trust role tier bands.

---

## 6. Eight-Phase Implementation Checklist (Phases 0–7)

- [x] **Phase 0 — Project Foundation, Schemas & Dual-Res Boot Shell**
  - Git LFS setup (`*.pdf`, `*.png`, `*.zip`), baseline push, Narrative Bible verification.
  - `docs/DESIGN_DOC.md`, 8 strict-typed `Resource` classes in `scripts/data/`.
  - `scenes/main.tscn` (`960x540` nearest-neighbor `SubViewport` + native `CanvasLayer` + live FPS/draw-call/triangle `PerfDebugHud`).
  - Headless verification: `tests/test_phase0_bootstrap.gd`.
- [ ] **Phase 1 — Rendering Pipeline, Shaders, 5x7 Glyphs & Modular Venues**
  - `EventBus` autoload, flat-shaded 3-step toon shader, 2px near-black inverted-hull outline shader, optional 32-step/channel posterize pass.
  - Procedural 5x7 bitmap glyph quad mesh builder (`0–9`, `A–Z`, punctuation).
  - Runtime modular `SurfaceTool`/`ArrayMesh` venue builder for all 5 tiers (`DRIVEWAY`, `PARK`, `SCHOOL_GYM`, `COLLEGE_ARENA`, `PRO_ARENA`) with painted court lines, baked vertex-color AO, multi-part seeded props, team color slot `[4]` overrides, and `MultiMeshInstance3D` crowd (`>= 8` variants x `12` swatches, idle/cheer/groan states).
  - Runnable venue gallery test scene + headless verification `tests/test_phase1_venues.gd` (triangle, draw-call, and light-count budgets).
- [ ] **Phase 2 — Procedural 16-Joint Character Rig, Animations & MyPLAYER Builder**
  - Named `Node3D` joint rig (`hips`, `spine`, `neck`, `head`, `shoulder/elbow/wrist` x2, `hip/knee/ankle` x2) driven by `BodyTypeData` + `PlayerData` (height, weight, wingspan, 10 skin swatches, 12 procedural box-mesh hair/headwear styles, accessories, 5x7 jersey numbers & names).
  - Procedural keyframe animation Resource system (15 clips: `idle`, `jog`, `sprint`, `dribble L/R`, `crossover`, `step-back`, `jump shot`, `layup`, `dunk`, `block`, `steal`, `pass`, `celebrate`, `dejected`, `cutscene gestures`) with anticipation, squash/stretch, follow-through, and IK-lite hand snap to ball.
  - 4-step MyPLAYER Builder UI (Identity, Vitals/Physicals, Build/Caps + 5 Archetypes + Build Name generator, Live 3D Appearance preview) with touch + gamepad navigation.
  - Runnable rig & builder test scene + headless verification `tests/test_phase2_rig_builder.gd`.
- [ ] **Phase 3 — 3v3 Half-Court Core Gameplay Loop & Controls**
  - Fixed-timestep 3v3 rules: two `2:00` halves, `12s` shot clock, 2s/3s (`6.75m` arc), check-ball at arc after make, first-to-score sudden-death OT.
  - Controls: touch primary (virtual left analog stick + `SHOOT`, `PASS`, `CROSS/STEAL`, `STEP`) + full gamepad parity.
  - Timing-release shooting (`0.55s` apex, `+/- 0.06s` green window, contest shrink up to 50%, seeded RNG + solved ballistic paths for swish/rim-in/rim-out/airball), On Fire state (`3` straight makes -> `+10%` window + flat-colored flame geometry).
  - Behind-and-above broadcast camera (`FOV 55`, ~`9m` follow, smooth damping, shot pull-in).
  - Runnable playable 3v3 sandbox scene + headless verification `tests/test_phase3_gameplay.gd`.
- [ ] **Phase 4 — 3v3 AI, Teammate Grade, Coach Trust, Upgrades & Procedural Audio**
  - Playstyle-driven 3v3 teammate/opponent AI (spacing, screens, off-ball cuts, closeouts, rim contests, extra-pass reads).
  - Live `TeammateGradeConfig` evaluation, Coach Trust & Role Tier progression (bench check-in simulation at Bench End/Rotation), Skill Point upgrades (0–99 build-capped).
  - `CareerState` & `AudioSynth` autoloads: 100% procedural `AudioStreamWAV` generation (per-NPC Hz dialogue blips, swish, rim clank, chain net rattle, sneaker squeak, ball bounce, whistle/horn, crowd reactions, synth intro hooks).
  - Runnable AI scrimmage + audio test scene + headless verification `tests/test_phase4_ai_audio.gd`.
- [ ] **Phase 5 — Narrative Bible Data Packs, Cutscenes, Dialogue & Phone Feed**
  - Complete typed data generation matching `docs/open_lane_narrative_bible.pdf` 1:1: all 48 real teams (`6 HS`, `12 NCAA`, `30 NBA`), all 40 NPCs (`NPC_01`–`NPC_40`), all 16 Key Games (`KG_01`–`KG_16`), `StoryNodeData`, `ChoiceData`, 12 Side Quests (`SQ_01`–`SQ_12`), 6 Sponsors, 60 Social Posts (`POST_01`–`POST_60`), 5 Phone Message Threads, and 10 Cutscene Camera Shot Resources (`CS_01`–`CS_10`).
  - Dialogue runner (strict `<= 18` word pacing + procedural pitch blips + gesture triggers), choice UI (`<= 8` word phone-safe buttons), and in-game Phone Feed/SMS UI (`<= 140` chars).
  - Runnable cutscene & dialogue test scene + headless verification `tests/test_phase5_narrative_data.gd` (validates every foreign key, word cap, char cap, and team color).
- [ ] **Phase 6 — Full Career Spine (Prelude to Epilogue), Playoffs & Save System**
  - End-to-end playable career progression: Prelude (Driveway & Island Park) → Act 1 (Dunbar HS & OHSAA Playoffs) → Act 2 (Signing Day 6 Offers) → Act 3 (NCAA, VoltEdge Permanent Choice #1, March Madness) → Act 4 (NBA Draft Stock Bands, Summer Showcase, Rookie Year, GM Leak Permanent Choice #2) → Acts 5–6 (Pro Prime, Free Agency, 4-Round NBA Playoffs, 4 Finals Win Backstory Cutscenes) → Epilogue (4 Career Endings resolver).
  - Side Quest tracker, Sponsor offer escalation engine, and `SaveSystem` persistence.
  - Runnable career flow & ending simulator scene + headless verification `tests/test_phase6_career_flow.gd`.
- [ ] **Phase 7 — Polish, Performance Hardening, Touch/Gamepad QA & Release Readiness**
  - Full-career end-to-end stress soak across all 5 venue tiers verifying `<= 120,000` visible triangles, `<= 150` draw calls, `<= 6` lights/surface, and 60 fps frame pacing.
  - Touch layout ergonomics (landscape safe-area margins) and complete gamepad focus traversal across every menu and hub screen.
  - Final zero-warning static analysis & regression suite (`tests/test_phase7_release_gate.gd`).

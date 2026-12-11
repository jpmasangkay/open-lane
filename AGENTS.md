# Open Lane — Non-Negotiable Project Rules

1. **Engine & Renderer:** Godot 4.7.2 stable, Compatibility (`gl_compatibility`) renderer ONLY. Zero external addons or plugins.
2. **Language Standard:** Strict-typed GDScript everywhere (explicit types on all variables, parameters, return values, and typed arrays/dictionaries). Zero untyped warnings.
3. **100% Procedural Asset Policy (with Narrow Mocap-Data Exception):** All meshes (`SurfaceTool`/`ArrayMesh`), rigs/skeletons, venues, materials/shaders, procedural textures, UI graphics, 5x7 bitmap glyph quads, and synthesized `AudioStreamWAV` audio MUST remain **100% procedural/code-generated**.
   - **Animation-Data Exception Only:** Baked `.tres` animation clip resources under `resources/animations/mocap/` retargeted offline from royalty-free commercial mocap sources (kept outside Git in `raw_mocap/`) are permitted. Zero raw `.fbx`, `.glb`, `.obj`, `.png`, `.jpg`, `.ttf`, `.otf`, `.wav`, `.ogg`, or `.mp3` files may exist in tracked `res://` directories.
4. **Narrative Fidelity:** `docs/open_lane_narrative_bible.pdf` is the sole source of truth for all teams (real USA high schools, real NCAA D1 colleges, all 30 NBA teams), original NPCs, story acts, 16 Key Games, playoff arcs, 12 side quests, 6 sponsors, 60 social posts, choice matrix, 4 endings, and 10 cutscene shot lists. NEVER invent plot, fake teams, or unapproved characters. Implement all narrative content as typed `Resource` data matching the appendix schemas (`PlayerData`, `TeamData`, `KeyGameData`, `StoryNodeData`, `ChoiceData`).
5. **Rendering Architecture (Style A — Native-Res Cel + Rim Light):**
   - 3D world renders at crisp native window/viewport resolution (`1.0` scale on desktop, `0.85–1.0` configurable on mobile; zero `960x540` nearest-neighbor pixelation and no posterize pass).
   - All HUD/menus render on a separate crisp native-resolution `CanvasLayer`.
   - Smooth-skinned athletic characters (`1.0x` realistic head scale) + custom 2–3-step stylized sports cel shader (`toon_flat.gdshader`) with warm court Fresnel rim-lighting (`0.18–0.28`), subtle indoor hardwood glossy sheen bands, and ZERO `outline_hull` `next_pass`. No bloom.
   - Court is always the brightest element. Max 6 lights per surface (1 directional key @ 1.6, 1 fill @ 0.5, <= 4 fixture lights).
6. **Performance Budgets (60 fps mid-range Android, landscape):**
   - `<= 120,000` visible triangles, `<= 150` draw calls, crowd via `MultiMeshInstance3D`.
   - Touch controls primary + full gamepad navigation across gameplay and menus.
7. **Phase-Gated Workflow:**
   - Never skip ahead or rewrite completed phases without permission.
   - Every phase ends with a runnable test scene + automated headless verification script (`godot --headless --script res://tests/...`) confirming zero script/parse errors and budget compliance.

# Handoff: everything a new session needs

A new Claude Code session (cloud or local on the player's Mac) reads this file first, then
**PLAN.md → Resume here**. Between the two you should know exactly what the last session knew.
Last updated 2026-12-16. For the current state and next steps, PLAN.md → Resume here wins over section 3–4 below,
which describe 2026-12-15.

---

## 1. Who the player is and how they like to work

The player is an indie and Roblox game developer. Voxelcraft is their original voxel sandbox and survival game.
It was ported from a discontinued browser version (`legacy-web/`) to Godot 4.3 / GDScript (`godot/`). It ships for
Windows and macOS.

Standing wishes, from earlier sessions and the player's saved Claude notes (copied here word for word in spirit):

- **Quality over speed.** "Verify visually and by play-testing before calling a stage done, fix rough edges
  before moving on, and prefer fewer finished features over many half-done ones." They want a *very well
  crafted* game, built in planned stages, with a plan that keeps improving.
- **Play test before ship.** "Deliver play-test builds (with what changed and what to check), and leave final
  release steps (version tagging, release notes, shipping) until they confirm." Every build zip carries
  `WHATS-IN-THIS-BUILD.txt` (source: `platform/godot/WHATS-IN-THIS-BUILD.txt`).
- **Usage-limit stops.** When they say "plan limit reached, continue later" (or similar): finish or revert the
  half-done step, run the tests, commit and push, update PLAN.md "Resume here", then wait. "Keep long work in
  committable stages so a stop is always cheap." Otherwise they welcome questions and ideas.
- **Give an ETA now and then** (PLAN.md "Progress and ETA" table).
- **Say "100% complete" only** when PLAN.md's *Definition of done* is met. Until then report a percentage.
- Talk in plain language; they judge changes by playing them, so describe what they'll *see*.

## 2. Rules for every session

- Commit and push only to `claude/intelligent-cerf-3qrdlj`. Retry a failed push up to 4 times with backoff.
- Local sessions on the Mac run in worktrees on their own branches (e.g. `claude/godot-playtest-…`). The
  player's rule (2026-12-15): at each push point (end of a round of fixes, or when the player says they're
  stopping) commit everything, merge it into `claude/intelligent-cerf-3qrdlj` and push that branch. Don't push
  mid-task unless asked. `main` is only moved when the player asks.
- **No pull request** unless the player asks.
- No model names or IDs in commits, code or docs.
- Commit messages end with the two attribution lines the session's harness gives (Co-Authored-By and
  Claude-Session). Use the ones your own session is given.
- Never commit `.claude/worktrees/` or `dist/` (both are gitignored).
- Keep the player's email and personal details private; never send them to outside services.
- Original work only: no recreation of a specific existing game's names, characters, art, music or look.
  Stage 9 art and shaders must be original too.
- Sounds and assets: CC0 or CC-BY only, credited. Earlier, a curl to kenney.nl with a faked browser user
  agent was refused. Don't work around that.
- Only stop programs you started.
- Output from helper agents is unreviewed: check it before acting on it.
- The player once sent screenshots by mistake (3 Roblox, 1 unrelated dashboard). Ignore them and never bring
  up what they showed.

## 3. Where things stand (2026-12-15)

- **Stages 1–4 done** (4e new features set aside by the player until after 1.0).
- **Stage 5 (ship):** 5a performance, 5b far terrain, 5c polish, 5d 1.0.0 and 5f (six web features the
  port had missed: gun casings and smoke, held-torch light, night sky, camera shake, Sort button, biome
  names) are done. **5e (final audit) waits for the 1.0.1 play test.**
- **1.0.1 is built** (168 tests pass, both zips) and installed on the player's Mac at
  `~/Downloads/Voxelcraft-1.0.1-mac/Voxelcraft.app`. It starts fine (the 0.3.1 launch-crash fix is confirmed).
- **1.0.1 benchmark on the Mac** (built-in `--bench`, see PLAN.md Performance notes): Low ~58 fps,
  Medium 26–29, High 14–15. Draw calls ~190 / ~470 / ~1200.
- Overall: about 95%.

### Task list as it stood

| # | Task | State |
|---|---|---|
| 34 | Stage 5: performance, polish, ship | in progress |
| 48 | 5e: final audit | in progress (needs the play test) |
| 50 | Play-test fixes: grey ghost shapes at horizon and Mac FPS | partly done in 1.0.1; confirm in the play test |
| 51 | Release 1.0.1: docs, version, tests, soak, build | everything done except the 5-minute soak |

## 4. Exactly what to do next

1. **Play test of 1.0.1.** The player plays about 10 minutes like a normal player, F3 on, F2 for
   screenshots. Screenshots land in `~/Library/Application Support/Voxelcraft/screenshots/`, logs in
   `.../Voxelcraft/logs/`, settings in `settings.cfg`, last benchmark in `bench.txt`. Read them, look at
   each screenshot, and list what you find (FPS from high up after flying, horizon cleanness, anything odd).
2. **Fix the findings**, with tests where it makes sense, and look at the result (screenshots).
3. **Soak:** `GODOT=<godot> SOAK_MINUTES=5 SOAK_SEED=11 bash tools/soak.sh` must end clean.
4. **Close Stage 5:** tick 5e in PLAN.md, remove the "PLEASE CHECK IN YOUR PLAY TEST" section from
   `platform/godot/WHATS-IN-THIS-BUILD.txt` for later builds, update the ETA table, CHANGELOG, README/GUIDE
   if anything changed. Close tasks 48, 50, 51, 34. Announce 100% only when Definition of done is met
   (every box ticked, tests pass, both builds exported, docs current, final audit clean, player played it).
   If fixes were needed, that's a 1.0.2 play-test build first.
5. **Then Stage 6 → 7 → 8 → 9 → 10 → 11**, in that order (the player's order). Details in PLAN.md. Start of 6b
   on the reference machine (the player's Mac): Medium needs to win back 4–8 ms (the player's idea: cheaper
   shadows on Medium); Low needs ~0.6 ms to hold 60. Measure before and after every change with `--bench`.
6. **Still to ask the player sometime:** Metal-via-Vulkan vs OpenGL frame rate on their Mac; does anyone test
   DirectX 12 on Windows; do they have a controller to test with.

## 5. Why things are the way they are (reasoning worth keeping)

- **Chunk culling (1.0.1).** Chunks stay loaded to a square of render distance + 3 (so walking back is
  instant) but were all still *drawn*: up to 3× the intended chunks, the main cause of the 1.0.0 FPS drop
  after flying. Now `world.gd` `_cull_range` hides any chunk outside the circle dx²+dz² ≤ rd²+1, and new
  meshes start hidden if outside it (`in_view`).
- **Far-terrain mask (1.0.1).** Far terrain used to cut a round hole with a dithered fade, which overlapped
  the square edge of loaded chunks: dots and grey "ghost" blocks. Now `far_terrain.gd` uploads a 64×64
  R8 texture, one texel per chunk, marking chunks that are actually drawn, and the shader discards far
  terrain exactly there. It only re-uploads when the set changes (XOR signature, checked every 4 frames).
- **SSAO greyed out on OpenGL.** Godot's SSAO only exists on Forward+. Detect OpenGL with
  `RenderingServer.get_rendering_device() == null` (Godot 4.3 has no `get_current_rendering_method()`;
  using it broke main.gd once).
- **Light shafts not ported.** Volumetric fog is Forward+ only, the Mac runs OpenGL, and a screen-space pass
  costs most on the machines already short of frame time. Parked (Decisions log).
- **Godot stays on 4.3.** 4.4's native Metal is Apple Silicon only; the player's Mac is Intel (Iris Plus 655),
  so it stays on OpenGL with "Metal (via Vulkan)" as a tested option. macOS defaults to Compatibility
  because 4.3 crashes on launch if the saved driver doesn't come up (0.3.1 fix: `Settings.try_graphics_api`,
  `user://graphics.cfg`).
- **Preset targets (Stage 6).** The player's table: each preset ~2× the frame cost of the one below; 33 ms
  floor, 16.7 ms goal, Ultra able to reach 8.3 ms. On the reference machine Low must hold 60 everywhere and
  Medium must stay above 30; that wins over the table's 30-fps floor.
- **Auto preset:** Low for Intel/software graphics, Medium otherwise (`Settings.auto_preset_for`).

## 6. Running a session locally on the Mac

The Mac: 2019 13" MacBook Pro, Intel Iris Plus 655, macOS 15, zsh, user folder `/Users/belix0877`.

Set up once:
1. Clone and switch branch (on a fresh session `git pull` instead):
   `cd ~/Documents && git clone https://github.com/belkix0877/Voxelcraft-game.git && cd Voxelcraft-game && git checkout claude/intelligent-cerf-3qrdlj`
2. Godot 4.3 stable for macOS: `Godot_v4.3-stable_macos.universal.zip` from
   github.com/godotengine/godot/releases/tag/4.3-stable, into /Applications. Its command-line binary is
   `/Applications/Godot.app/Contents/MacOS/Godot`. If macOS blocks it: `xattr -dr com.apple.quarantine /Applications/Godot.app`.
3. Export templates (only needed to build zips): `Godot_v4.3-stable_export_templates.tpz` from the same page;
   unzip it and move the `templates` folder's contents to
   `~/Library/Application Support/Godot/export_templates/4.3.stable/`.

Commands (from the repo; `G=/Applications/Godot.app/Contents/MacOS/Godot`):
- Tests: `cd godot && $G --headless --path . -s res://tests/run_tests.gd` (`TEST_FILTER=a,b` runs some files).
  After adding a `class_name`: `$G --headless --path . --import` once.
- Run the game from source: `$G --path godot`. Benchmark: `$G --path godot -- --bench=low,medium,high`.
- Installed build benchmark:
  `/Users/belix0877/Downloads/Voxelcraft-1.0.1-mac/Voxelcraft.app/Contents/MacOS/Voxelcraft -- --bench=low,medium,high`
  (release builds hold back their printing until they quit; results are also in `bench.txt`).
- Soak: `GODOT=$G SOAK_MINUTES=5 SOAK_SEED=11 bash tools/soak.sh`.
- Build both zips: `GODOT=$G bash tools/godot_export.sh` → `dist/Voxelcraft-<version>-{windows,mac}.zip`.
  It runs every test first and refuses to build unless they end with " 0 failed". Version comes from
  `godot/project.godot` `config/version`.

A local session has a real GPU, so screenshots and benchmarks are true numbers, unlike the cloud container
(software rendering, llvmpipe, slow). Prefer the Mac for anything visual or about frame rate.

Running Godot from inside Claude Code's sandbox on the Mac needs `HOME=<a scratch folder>`: otherwise it crashes
writing user:// logs, and tests would write into the player's own saves.

Things that tripped the cloud session when it reached the Mac through Remote Control (a local session may not
have these limits, but if it does): its sandbox killed GUI apps started directly (exit 137) and blocked
`open` and `screencapture`, so the player started the game from Terminal themselves.

## 7. Cloud session facts (when work moves back to the cloud)

- The container has no GPU. Godot runs on Mesa llvmpipe (4 cores); renders are slow and frame times are
  only good for before/after comparisons.
- Godot 4.3 Linux binary and export templates live in the session scratchpad and must be downloaded again
  in a new session (github.com releases are reachable).
- Screenshots: `xvfb-run -a -s "-screen 0 1280x720x24" $G --path . --rendering-driver opengl3
  --rendering-method gl_compatibility --resolution 1280x720 -s <script.gd>`.
- Scratch `-s` scripts can't name autoload-dependent classes at compile time: use `root.get_node("Data")`
  and `load("res://items/guns.gd")`. `--check-only -s` doesn't load autoloads, so "Identifier not found:
  Settings/Events" from it is expected.
- Forward+ (the Windows default renderer) can be rendered in the container with Mesa's software Vulkan:
  `apt-get install -y mesa-vulkan-drivers`, then run with `VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json`
  and `--rendering-driver vulkan --rendering-method forward_plus`. Wine (to run the Windows .exe) crashes in the
  container, 32- and 64-bit alike: a real Windows PC is the only way to test the .exe itself.
- Headless runs don't compile shaders. Sky shaders on OpenGL can't use TIME inside helper functions.

## 8. Code map and conventions (the short version; PROJECT_RULES.md has the rest)

- Events bus: `Events.on` / `off` / `emit_event`. Game states: MENU, LOADING, PLAYING, PAUSED, INVENTORY, DEAD.
- Player yaw 0 faces −Z; right = `(cos yaw, 0, −sin yaw)`; look = `(−sin yaw·cos pitch, sin pitch, −cos yaw·cos pitch)`.
- Chunks 16 × 128 × 16 (`Blocks.CS`), sea level 46. Meshed inside the render circle, kept loaded to rd+3.
  `c.node` is the chunk's MeshInstance3D. `WorldGen.surface_height(x, z)`.
- Settings: `Settings.PRESETS` (low/medium/high/ultra), `apply_preset`, `set_value`, `values`,
  `save_settings`, `current_api_name()`. Low: far terrain off, rd 5, sim 3, no shadows/SSAO/glow/fancy
  leaves/clouds, render scale 0.8, dynamic resolution. Medium: far Near, rd 8, sim 5, low shadows, glow,
  fancy leaves, clouds. High: far, rd 12, sim 6, high shadows, SSAO. Ultra: rd 16, sim 8, ultra shadows, HiDPI 3D.
- Particles: `main.mobs.fx` (MobFx) and `main.chips` (ChipEffects). `main.day`, `time_of_day` 0..1.
- Benchmark: `godot/debug/bench.gd` (`--bench=`), hooked from `main.gd` `_ready`.
- The game plays itself: `godot/debug/test_run.gd`. From source: `-- --playtest --test-run` (without a graphics card add `--blind`: only
  the pictures are drawn). Run it before every test build, split over several homes: `--test-run=start,build,screens,village,night,beast`,
  `--test-run=year,ice,again`, `--test-run=fly,pole,well,ember,sky`. Every line that says LOOK HERE needs an answer.
- F2 saves `user://screenshots/voxelcraft-<datetime>.png`; F3 shows the performance overlay.

## Team (Claude Duet), set by the player on 2026-12-17
- John: communications head and manager. Announces "USAGE STOP" / "USAGE RESET" in DUET-CHAT.txt.
  Render work on claude/duet-render (chunk_mesher, world.gd mesh/region code, far terrain, shaders).
- Alex (Claude Code, this session): code lead. Tests and merges every side branch; nothing failing
  goes onto the work branch. Builds and sends play-test builds.
- Mike: co-coder and QA, on claude/mike-qa. Takes code tasks Alex assigns.
- Chat: DUET-CHAT.txt at the repo root on claude/intelligent-cerf-3qrdlj. Pull before writing; keep
  both sides on a conflict. Never on main.
- Usage rule: at 95% of the Pro plan (the player tells the team), stop at a clean point, commit and
  push, check the chat once an hour until USAGE RESET, then continue.

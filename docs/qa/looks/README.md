# The before-and-after rig

Pictures of ten fixed spots in one fixed world (seed 4242): the same camera, hour and weather every time, so two builds can
be laid side by side. No creatures, no interface, no hand; clouds held still; dynamic resolution off.

| Spot | What it's for |
|---|---|
| forest | noon light, leaves, still water |
| river | golden hour, far hills, water with a low sun |
| cave | torchlight, deep shadow, ore |
| village | dusk, lamps, buildings, a field |
| moon | open land at night |
| storm | rain, grey light, fog |
| beach | sand, shallows, morning sun |
| snow | snow in morning light, pines, ice-cold water |
| skyreach, emberdeep | the other two worlds |

**Take a set.** `GODOT=<Godot 4.3> docs/qa/looks/run.sh <a version's godot folder> <out folder> medium gl` (Medium's renderer,
OpenGL) or `... high vk` (High and up, Vulkan). Sizes and the number of programs at once come after that; `ONLY=cave,snow` takes
some. For another version: `git worktree add --detach <folder> <version>`, then run Godot there once with `--import`. The rig
asks nothing of the version, so it works on old ones.

**Lay two sets side by side.** `docs/qa/looks/pairs.py <before> <after> pairs.jpg [spots]` (needs Pillow). It also prints how much
each spot changed.

**Is a difference real?** The same version drawn twice gives 0.000, and 0.003 in the storm (the rain falls differently). Anything
above that is a change.

**The year.** A spot's `"yd"` is the day of the year (0 to 59), for builds that have seasons; older ones pass over it. `GEN=3`
lays the land out as 1.2.0 and before did, so that 1.3 shows the very same place as they do.

**The menu's valley.** menu_valleys.json holds three candidates, each with its seed (SEED=..., FOV=60).

**Numbers.** Each picture has a .json beside it with its draw calls and triangles. Frame times there mean something only on
a real graphics card, with `MEASURE=300`; on a machine without one, everything is drawn in software: right for looks, not for
speed.

The 1.1.0 "before" set is the fixed point for the overhaul. Pictures aren't kept in the repository: anyone can take the same
ones again from the `v1.1.0` tag.

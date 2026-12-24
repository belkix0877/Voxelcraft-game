# The before-and-after rig

Pictures of fixed spots in one fixed world (seed 4242): the same camera, hour and weather every time, so two builds can be
laid side by side. No creatures, no interface, no hand; clouds held still; dynamic resolution off.

UNDER WAY. `looks.gd` (the rig) and `run.gd` (starts it) work: the first test picture came out right. Still to do: choose the ten spots
from `candidates.json`, write them down in `spots.json` with fixed heights, a `run.sh` that does it all for any git version,
the 1.1.0 "before" set on Medium (OpenGL) and High, and a script that lays pairs side by side.

Pictures can be taken on a machine without a graphics card (drawn in software: right for looks). Its frame times mean
nothing there: real ones come from the player's Mac.

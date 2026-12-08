# Sound credits

Every recorded sound effect in Voxelcraft comes from packs released under **CC0 1.0** (public domain): free to use, change and sell, with no attribution required. We list them anyway, with thanks. The sounds were trimmed, levelled and re-encoded by `tools/build_sounds.py`; music, ambience and the rest of the effects are synthesized live by the game.

| Used for | Pack | Author | Source |
|---|---|---|---|
| Footsteps on stone, sand and grass | Fantozzi's Footsteps (Grass/Sand & Stone) | qubodup | https://opengameart.org/content/fantozzis-footsteps-grasssand-stone |
| Footsteps on gravel and snow | 42 Snow and Gravel Footsteps | qubodup | https://opengameart.org/content/42-snow-and-gravel-footsteps |
| Wooden footsteps, doors, cloth, gun clicks | 50 RPG sound effects | Kenney | https://opengameart.org/content/50-rpg-sound-effects |
| Digging, breaking and placing stone, glass, metal | 75 CC0 breaking / falling / hit sfx | rubberduck | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx |
| Chopping and breaking wood | 35 wooden cracks/hits/destructions | qubodup | https://opengameart.org/content/35-wooden-crackshitsdestructions |
| Hits and getting hurt | 37 hits/punches | qubodup | https://opengameart.org/content/37-hitspunches |
| Explosions | 100 CC0 SFX | rubberduck | https://opengameart.org/content/100-cc0-sfx |
| Explosions | 25 CC0 bang / firework SFX | rubberduck | https://opengameart.org/content/25-cc0-bang-firework-sfx |
| Menu clicks | 51 UI sound effects (buttons, switches and clicks) | Kenney | https://opengameart.org/content/51-ui-sound-effects-buttons-switches-and-clicks |
| Splashes, slimes | 40 CC0 water / splash / slime SFX | rubberduck | https://opengameart.org/content/40-cc0-water-splash-slime-sfx |
| Shamblers, void stalkers, boss roars | 16 Monster Growls | StarNinjas | https://opengameart.org/content/16-monster-growls |
| Sheep | Sheep Baa | AntumDeluge | https://opengameart.org/content/sheep-baa |
| Gunshots | The Free Firearm Sound Library | bart | https://opengameart.org/content/the-free-firearm-sound-library |
| Shotgun pump | Shotgun Reload Sound effects | zer0_sol | https://opengameart.org/content/shotgun-reload-sound-effects |

To rebuild `sounds.js`, download and extract these packs into one folder (the firearm library into a `guns/` subfolder) and run `python3 tools/build_sounds.py <folder>`. It needs Python 3 with NumPy, and ffmpeg.

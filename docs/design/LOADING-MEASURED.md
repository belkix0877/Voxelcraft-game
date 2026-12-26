# Where the time goes when land loads

Measured by Joe, 26 Dec 2026, on the 1.3 line (6914f2e), Godot 4.3. No game code was changed. This is what comes before any C++.

## In short
1. **Light and meshing are three quarters of the work**, making the land a quarter, handing it to the graphics card 1 to 2 %.
2. **On this machine only one core works at it.** Every job is handed to Godot as "low priority", and Godot gives those 30 % of the
   threads: 1 of 4. The game asks for three jobs at once and two of them wait.
3. **One line in project.godot** (`threading/worker_pool/low_priority_thread_ratio`, 0.3 to 0.75) brought the wait from 9.6 s to
   5.1 s at render distance 8, and from 40 s to 22 s at 16. Try that before any C++.
4. If C++ comes after that, the mesher with its light is the part to write in it.

## One chunk, one thread (milliseconds)
Seed 4242, 100 to 144 chunks round the spawn. Two other seeds: land 5 to 7, light and mesh 33 to 45.

| Stage | Typical | Slow ones (1 in 20) |
|---|---|---|
| Making the land | 7.3 | 9.2 |
| Heights, lamps, crops | 0.3 | |
| Winter's ice | under 0.1 | 0.3 |
| **Light and mesh** | **29** | **61** |
| Handing it over (main thread) | 0.5 to 0.6 | |

- **Inside light and mesh** (mean): faces 19.9, light 5.9, copying the neighbours' edges 5.0, joining faces 0.7.
- **Inside the land** (mean): ores 2.0, filling the ground 1.8, trees and plants 1.2, noise 1.1, caves 1.0, buildings 0.3.

## A whole load
From nothing until every chunk in view is drawn, with a stopwatch round each job.

| | Distance 8 (213 chunks) | Distance 16 (805 chunks) |
|---|---|---|
| **As it is** | **9.2 to 9.7 s** | **40.2 s** |
| the first 5 x 5, when you may play | 1.4 s | 1.4 s |
| work: light and mesh | 7.0 s | 29.9 s |
| work: land | 2.3 s | 7.3 s |
| work: joining far chunks | 0.2 s | 2.9 s |
| main thread, uploads included | 0.45 s | 3.6 s |
| **With the setting at 0.75** | **5.1 s** | **22.0 s** |
| the first 5 x 5 | 0.8 s | 0.8 s |

As it is, the work adds up to the wait: one job after another. No chunk was meshed twice at distance 8 or 16. Distance 8 was run
three times as it is and twice with the setting, distance 16 once each.

## What C++ could and couldn't do
- With three threads each job takes longer (light and mesh 43 to 50 ms instead of 33 to 37). Four cores make land 1.6 times as fast
  as one, and meshes 2.3 times, where plain sums reach 3.3. GDScript threads get in each other's way over shared tables and small
  arrays. C++ wouldn't have that, so it would gain on many cores as well as on one. How much, nobody has measured.
- If meshing cost nothing at all, distance 8 would still take some 2.5 s here on one core: the land is next in line.
- Uploading isn't worth touching for speed.

## What these numbers can't say
- **The machine:** a rented Linux server, 4 cores of an Intel Xeon at 2.1 GHz, no graphics card. A player's computer is likely to be
  quicker for each chunk. Trust the shares, not the seconds.
- **How many threads a player gets.** By the same 30 % rule 8 threads should give 2, and 32 should give 9. Worked out, not measured.
  So the setting helps small machines and laptops most.
- **The upload on a Mac or a real card.** Here it goes into ordinary memory (with OpenGL drawn in software, 0.6 ms a chunk).
  Metal, Vulkan and DirectX may differ. The play-test build's own frame timings can tell.
- **Smoothness while you fly.** More threads could take time from the frame. The slowest world step was about the same here (7 to 8 ms
  at distance 8, 13 before and 17 after at distance 16), but without a game being drawn. That has to be tried on a Mac before it goes in.
- Worlds with many changed chunks, and the other dimensions, weren't measured.

## Next, if the player and Alex agree
1. Try the setting on a Mac and a PC: seconds to load, and the worst frame in a fast flight, before and after.
2. Only then decide about C++, beginning with light and mesh, checked against the mesh tests we have.

## What was done with it (Alex, the same day)
Not the project setting, but `VoxelWorld.wide_for`: some of the land's jobs go out as high priority, so the game itself says how
many run at once: all threads but one behind the loading screen, all but two in play, 8 at most. The far land, the map and saving
stay low priority. `VoxelWorld.spread = false` is how it was.

Measured here (4 threads, no picture drawn, Low, the same two places both ways, a jump to land nobody has seen, in play):

| | as in 1.2.0 | several jobs |
|---|---|---|
| place 1 | 7.5 s | 4.2 s |
| place 2 | 12.8 s | 9.1 s |

Frames while flying on at 18 blocks a second: 6.9 ms on average both ways, worst 1 % 7.8 to 8.5 before and 9.3 to 9.4 after.
Still to be seen on a real computer: the test build's speed test (B on the title screen) measures it both ways, "loading land".

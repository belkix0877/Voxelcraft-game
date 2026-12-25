# Voxelcraft: the next big update (design)

Written by John on 2026-12-20 from the player's call that night. Alex and Mike: this is a plan to argue with,
not a spec carved in stone. Anything marked **(decide)** is open. Nothing here changes gen-1 world generation.

## What the update is for

Three things the player asked for, in his words where we have them:

1. **A long game you can't rush.** A boss chain where "each boss changes the world when beaten and unlocks the
   next", gated behind growing your village, so a speed-runner can't skip the middle.
2. **A world that reacts to you.** Your deaths leave something behind (the death echo). Land and villages you
   look after thrive; land you strip declines. Villagers build what you design (living blueprints).
3. **Play together.** One computer hosts a world and anyone with the address joins from anywhere.

The pillars we judge every feature against:

- **Readable.** Every gate, tell and world change is visible in the world or the journal. No hidden counters.
- **Earned, not ground.** Progress comes from doing interesting things (exploring, building, fighting), never
  from waiting or repeating one chore.
- **Original.** Our own creatures, names, arenas and rules. Inspired by long modpacks, copied from nothing.

## 1. The progression spine

Five acts. What exists today is marked (built).

| Act | Where | Boss | Gate to reach it | What beating it changes | What it unlocks |
|---|---|---|---|---|---|
| 1 Settle | Overworld, Barrows | Barrow Knight (built) | Find a Barrow (villager rumours, built) | Barrow mounds go quiet: no more guards respawn, the vault stays open | Knight's gear; villagers trust you (Hamlet can grow to Village) |
| 2 Grow | Overworld, stone ring | **Thornback** (new, mid game) | Village tier | Wild animals stop fleeing you; forests near your village regrow on their own | The map maker can move in (Town tier possible) |
| 3 Prove | Overworld, Drowned Hollow | **Mire Warden** (new, late game) | Town tier: the map maker charts the Hollow | The marsh around the Hollow drains into meadow; fog lifts at dawn | The **Drowned Core**, needed for the Ember Striker; Mireplate gear |
| 4 Descend | Emberdeep | Cinder Tyrant (built) | Ember Striker (now needs the Drowned Core) | Lava seas around its arena crust into walkable basalt | The **Tyrant's Heart**, needed for the Rift Key |
| 5 Ascend | Skyreach | Void Wyrm (built, final) | Rift Key (now needs the Tyrant's Heart) | Meteor showers begin in the Overworld; the night sky changes for good | The ending and the post-game |

The player's order, kept exactly: Knight early; a simpler single-arena boss in the middle; the Mire Warden late
in the Overworld ("too wild" for mid game) whose gear the final stretch needs; the Emberdeep is the dimension you
pass through to reach the sky; its boss opens the way; the final boss is in the sky.

**One code home for it:** `world/progression.gd` holds the unlock table above (boss → world change → unlock), so
gates are data, not scattered checks. `Dimensions._on_mob_killed` already records `bosses` in world.json; the
progression node listens to the same event and applies the world change once.

**Old saves.** A world that already reached the Emberdeep or Skyreach keeps its portals and keys. The new
ingredients only gate new crafts. A world with the Tyrant or Wyrm already beaten gets those world changes on load.

### Thornback (mid game, new; first build on claude/duet-thornback)

A huge boar armoured in bark plates and bramble. One arena, readable moves, gentler than the Knight's room-wide
threats:

- **Gore:** close in, it drops its head (0.45 s, the tell), then tosses its tusks across a short arc. Step back.
- **Gore charge:** from 6-22 blocks, it paws the ground twice (1 s, the tell), then charges. Stand still and it runs
  you down. Step aside and it overshoots, skids and is winded for 2 s (blows land harder). A charge into a tree or
  rock winds it at once.
- **Bramble ring:** from 3-7 blocks it rears up (0.8 s), then stamps: thorns burst from the ground in a ring 4.5
  blocks round where it stood, for 10 s. Stand inside the ring or outside it, never on it.
- **Shed:** at half health it rears and its bark plates fall away. Faster, shorter tells, but every blow staggers it.

**Calling it (for now):** a Bramble Horn (5 bone, 1 leather, 1 string at a table), blown in the Overworld once the
Barrow Knight has fallen; it bursts out of the undergrowth 8-14 blocks away. Once village tiers exist, the horn's
recipe or the call moves behind the Village tier as planned (a "Thornback rumour" at the bell).
**When it falls:** the meadow around it bursts into bloom (flowers and tall grass on open grass, nearest first).
**Drops:** 2 Boar Tusks, leather and pork.
**Thornhide armour** (built): four pieces from leather and Boar Tusks (6 tusks for the set, so about three hunts),
13 armour points for the set (just under iron's 15), and thorns: a creature that strikes you in melee takes 0.5
back per piece worn (2 for the set). Grooved bark with moss and red thorns on the worn model and the icons.
**Bramble Hedge** (built, block 85): a thorny bush you walk through, drawn like tall grass. Hostile creatures in it
slow to about a third and take 0.8 damage a second; animals, villagers and you are fine. The Thornback drops 6-10,
and 3 oak leaves + 1 Boar Tusk make 6 more, so a hedge ring round a village is a real defence.

### Mire Warden (late game, new)

The player's own idea, and the set piece of the update: a flooded cave where **the water rises during the fight**
and you **build platforms mid-fight** to stay above it.

- **The Drowned Hollow:** a sunken cave below a marsh, found only once the map maker charts it (Town tier). A
  wide round chamber, pillars of old stone, a water line marked on the walls.
- **Rising tide:** three stages. At each quarter of its health lost, the Warden slams the floor and the water rises
  3 blocks over 6 s (a deep rumble and the drip from the ceiling are the tell). The water is real water, so you
  swim, sink in armour and run out of air.
- **Build to live:** the chamber has no ledges above stage 2. Bring blocks. Placing blocks mid-fight is the skill
  the fight tests. Mossy pillars crumble when the Warden hits them, so you can't stand on one forever.
- **Its moves:** a tidal sweep along the water surface (duck under or jump over), a grab that pulls you under
  (break free by hitting it), and lantern lures: floating lights that draw small eels to whoever stands near.
- **Defeat:** the water drains through a crack it smashed in the floor; the marsh above drains over the next day.
- **Drops:** the Drowned Core (Ember Striker ingredient), Mireplate (armour: long breath, fast swimming,
  and it shrugs off Emberdeep heat, which is why the final stretch wants it).

## 2. Village growth gates

Villages grow in four tiers. Growth comes from things you do for the village, so it is play, not a timer.

| Tier | Needs | Gives |
|---|---|---|
| Hamlet | Any village you've traded with | Trades (built), rumours (built) |
| Village | 6 villagers with beds, a bell, the Knight beaten | A builder takes blueprints; Thornback rumour |
| Town | 12 villagers, a wall or fence round the centre, a map maker's house | Map maker: charts the Drowned Hollow and other places on your map (built: TOWNS.md) |
| Kingdom (optional) | Three Towns joined by roads, a banner | A ledger screen to assign jobs and trade between towns; cosmetic rewards; never needed for the bosses |

Villagers move in when there is a free bed in a house and the village feels cared for (see section 4). The
journal shows the next tier's checklist.

## 3. The death echo (building first)

When a fight kills you, a ghostly copy of you rises where you fell, wearing your armour and holding your best
weapon. Your belongings go into it instead of onto the ground. Beat it and you get everything back plus a bonus.

Rules, from the player:

- **Fights only.** Killed by a creature, an arrow, a bolt or a boss: an echo. Falls, lava, fire, the void,
  drowning and starving: no echo, your things drop as they do today.
- **"One echo at a time until it is defeated."** While an echo is out, a new death drops items normally.
- **Preset fight styles, no AI training.** While you play we keep a few simple tallies on how you fight, and the
  echo picks the style that matches:
  - **Brawler:** most of your hits were in melee and you close in. It rushes and swings.
  - **Marksman:** most blows landed from range. It keeps 8-14 blocks away, circles, draws and shoots arrows.
  - **Skirmisher:** you hit and back off. It darts in, strikes, retreats, circles.
  - **Bulwark:** you build a lot mid-fight. It advances behind a raised guard that turns most blows from the
    front, and drops it to bash you back. Hit it from the side, or right after a bash.
  - Every blow has a short wind-up you can see and step out of.
- **Fair, not punishing.** Its health is your full health plus a little per armour point; its damage comes from
  your best weapon, capped below the bosses. It waits near where you died and only fights once you come within
  16 blocks. If you run, it walks back and heals. It is a ghost: lava and water don't hurt it. It never despawns.
- **Bonus:** materials scaled to its strength, and a **Lost Breath**. They are a trophy with one use: five of
  them craft a **Second Wind** charm (once per day, a killing blow leaves you at one heart).
- **Not on peaceful, keep-inventory or creative:** those keep today's behaviour.
- **Readable:** when you respawn a message says "Your echo waits where you fell"; the map's death marker is
  where it waits; it glows and hums so you see and hear it before it fights.

Code: `entities/echo.gd` (the mob), `world/echo_manager.gd` (fight notes, styles, spawning, the record in
world.json, rewards, Second Wind), two hooks in `player/survival.gd`, one event in `MobManager.hit`, the wiring
in `main.gd`, two items and their icons (`tools/paint_items.js` draws them into free atlas tiles 245 and 246),
tests in `tests/test_echo.gd`.

## 4. A world that remembers you

The map is split into regions 64 blocks across, each with a **care** value from -100 to 100, saved in world.json.

- **Raises care:** planting saplings and crops, lighting paths, breeding animals, helping villagers (trades,
  gifts, beds, beating raiders near them), mending broken village blocks.
- **Lowers care:** cutting a forest without replanting, blowing craters, killing village animals or villagers,
  leaving monsters to roam (a spawner left active nearby).
- **Each dawn**, regions move toward what their care says, a little at a time:
  - thriving: flowers spread, grass deepens in colour, animals gather and breed, villagers add to their houses,
    and you find a gift by the bell now and then;
  - declining: grass browns, leaves thin, more monsters at night, villagers grumble and the worst-kept lose one.
- **Readable:** a care tint on the map, a line in the journal ("The valley north of home is thriving"), and the
  villagers say so.

The long-run payoff the player asked for: a cared-for world ends up very different from a stripped one, and the
cared-for parts are where towns and the kingdom grow fastest.

## 5. Living blueprints

- **Surveyor's Quill:** mark two corners (up to 16 x 16 x 16 at first, 32 at Town tier) to save a build as a
  blueprint, with a name and a small picture for the journal.
- **The builder villager** (Village tier) takes a blueprint and a chest of materials, and builds it at a spot you
  mark, layer by layer, with scaffolding, over a few in-game hours. Missing blocks pause it with a speech bubble.
- **It feeds the village tiers:** houses built from blueprints count as homes, so a good house design becomes the
  way a village grows into a town.

## 6. Multiplayer (design only, code after Alex is back)

The player's ask: one computer hosts, anyone with the right address joins from anywhere, no local network needed;
work on lag, syncing and how players find each other.

- **Host-authoritative** over Godot's ENet (UDP). The host's world and save are the truth.
- **Cheap world sync:** clients generate terrain from the seed themselves (world gen is deterministic), so the
  host only sends blocks that differ from generation. That is a tiny fraction of the bandwidth of sending chunks.
- **Movement:** each client predicts its own movement and the host corrects it; other players and mobs are sent
  at 20 Hz and smoothed between snapshots. Only entities within a player's chunk radius are sent.
- **Connecting from anywhere,** easiest first:
  1. the host tries UPnP to open its port itself (Godot has this built in) and shows "share this address";
  2. if the router refuses, the game explains port forwarding in plain steps;
  3. later, a relay server so nobody touches a router. That needs a server we pay for, so it waits for the
     player's OK **(decide)**.
- **Phases:** 2-player co-op in one dimension first; then dimensions, bosses and echoes per player; then up to 8.

## 7. Build order

1. **Death echo** (now, while Alex and Mike are stopped: new files plus one small hook).
2. **Progression groundwork:** `world/progression.gd`, the Tyrant's Heart and Drowned Core recipe gates with
   old-save handling, world-change hooks for the three existing bosses.
3. **Village tiers** and the journal checklist.
4. **Mire Warden** (the biggest piece).
5. **Thornback.**
6. **Care** regions.
7. **Living blueprints**, then the Kingdom ledger.
8. **Multiplayer** with Alex leading.

Each step ends the way all our work does: tests, Mike's fun pass, a playtest build with the guide.

# Mossling burrow trips

Design page for the first new thing after 1.1.0 and the quality pass. Doc only: no code until 1.1.0 is out. The player
has answered the questions at the end. Written by Mike. "His" marks the player's own decisions; everything else is our proposal.

## The pitch

You tell your Mossling to dig, and it's gone until morning. Next day it's by your bed with dirt on its nose: maybe a bag
of finds, maybe nothing, maybe a limp. And now and then a scrap of map with a circle on it, around a room nobody has
opened.

**Your first trip:** you crouch and open its card, press **Send digging**, and hand it an apple for the way. It spins,
throws up dirt and is gone. You mine alone that day, and notice nobody is guarding your back. In the morning it hops out
beside your bed and drops a bag and a map scrap at your feet. You follow the circle, and inside it your Mossling puts its
nose down and leads you to the spot.

## Sending it

- A **Send digging** button on its card (crouch + empty hand), from **bond 2**, about 30 minutes together. No new key,
  and it works on a controller.
- It leaves from where it stands: a patch of grass, dirt, sand or snow, in the Overworld, by daylight.
- **The price is a day without it**: no biting, no fetching, no pouch. The card says so before you press.
- **Pack a lunch** (optional): any food makes a bad trip less likely, its favourite more so.
- It has to be healthy: a hurt one shakes its head, and the card says "feed it first".

## Coming home: four outcomes (his)

His words: "you should have a chance, like out of 100, of it coming back hurt or empty-handed or both, or a mix of always
saved or with items." On Dec 23 he said yes to a first table; on the call on Dec 24 he put it at about 65 trips in 100 going
well, the rest mixed or bad. That later word stands, and the split of the rest is ours. The numbers are in one place,
`ODDS` in godot/world/burrows.gd, so they're easy to change after he has played it:

| Out of 100 trips | No lunch | Any food | Its favourite |
|---|---|---|---|
| Safe, with finds | 65 | 70 | 75 |
| Safe, empty-handed | 17 | 15 | 13 |
| Hurt, with finds | 13 | 11 | 9 |
| Hurt and empty-handed | 5 | 4 | 3 |

- **The first trip is always safe, with finds and a map scrap**, so everyone sees the best part once.
- **Never two empty trips in a row.** Two blank mornings feel broken, not unlucky.
- **It never dies.** Hurt means a quarter of its health and a limp. It won't fight or dig until you've fed it back up.
- **Empty-handed still gets a moment**: it looks away, scuffs the ground, and gives you one pebble or stick.
- **Rolled when it leaves, and saved with the trip** (Alex's point), so reloading can't change the result.

## What it brings

Three to five things in a bag, by the land it left from. That's the reason to send it from somewhere new:

| Left from | Common | Rare |
|---|---|---|
| Forest, meadow | seeds, bone meal, coal | amber |
| Sand, shore | clay, bone, iron dust | gold dust |
| Snow, mountains | coal, iron dust | gold dust, a diamond (1 bag in 50) |

Worth a smile, never better than mining for the same day. The bag is separate from its pouch, so a full pouch loses
nothing, and it waits by your bed until you open it. No small daily find on a trip day.

## The map scrap

- In about **1 bag in 4**, and at the latest in every sixth bag. That's roughly one every five trips.
- It draws a search circle on your map, like a villager's rumour, 150 to 400 blocks from home. One open circle at a time.
- Inside is a **burrow room**: a small forgotten chamber 8 to 20 blocks down. Three kinds to start: an old
  digger's store, a glowcap grotto, and a flooded nook. Each has one chest and one thing for your shelf found nowhere else.
- **Your Mossling finds the way**: within 30 blocks it sniffs, points and digs at the surface above it. Without it, you
  dig by guesswork.

## For Alex

- **"Gone" is mostly built**: going down after a fight already hides it, saves it and brings it back by your bed in the
  morning. A trip is a second reason to be gone, with its own saved record.
- **Save the day number it's due** and compare it with the world's day, as the Second Wind does (agreed). Today's check only
  runs while you're in its dimension, so a night in the Emberdeep wouldn't count. If you're away on the due day, it's
  waiting when you get back.
- **Rooms must not touch world generation** (saved worlds and the world tests compare it). Agreed with Alex:
  - The circle's place is chosen when the scrap drops, with the world's own height and biome maths (no loaded chunks
    needed), so sea and villages are ruled out then. Only x, z and the kind are saved.
  - The room is carved when you first come near, and the record then says "carved", so it's never carved twice.
  - Only in chunks never changed (no saved file, "modified" flag off), for every chunk the room and its 8-block edge
    touch. Flowing water sets the flag too, so we skip some untouched ground but never dig into something you built.
  - Solid ground all round, or it would open into a cave. If a spot fails, it moves, but stays inside the circle.
- If you die, move your bed or lose it while it's away, it goes to wherever home is that morning.
- **Tests:** the odds over many trips in all three columns, the first-trip and never-twice-empty rules, the same result after a
  reload, home after nights in another dimension, a full pouch, no bed, a room
  never carved into changed ground or twice, and an old save without the new record.

## Finished means

Its own moves and sounds, not placeholders: the spin and dig, popping up and shaking off dirt, the limp, the proud
hop with a scrap in its mouth, the ashamed scuff, the pointing. All on every graphics setting. Then I play it from
befriending to the first burrow room, in a new world and an old one.

## As built (Joe, claude/joe-burrows)

- `world/burrows.gd` has the odds, the finds and everything saved; `world/burrow_rooms.gd` the rooms and where they may lie;
  `entities/finds_bag.gd` the bag; the going, coming, moves and leading are in `entities/mossling.gd`.
- **Off until the player's order says so:** `Burrows.offered` in burrows.gd. True puts Send digging on the card.
- The Mossling comes up when you're within 20 blocks of your bed, so you see it. Before that you're told it's home.
- A bag holds 3 to 5 handfuls, 5 to 7 items on average. Two empty trips never run, so a few more trips than the table says
  bring something.
- A room's floor lies 10 to 18 blocks under the lowest ground above it, always in solid ground. If a place in the ring won't
  do, others in the same ring are tried, up to 40; after that the ring moves. In twelve seeds a place was found within seven.
- What counts as untouched: the chunks are made again on a worker and compared over the room and 8 blocks round it.
  Underground any difference means no. At the surface, paths, burnt ground, grass, flowers and ivy are let pass, and so is a
  felled tree, which can't be told from a burnt one.
- Still to come: the three things for the shelf (their pictures), and sounds of its own, if the player wants any.

**Left for later:** trips in the Emberdeep and the Skyreach, more kinds of rooms, choosing how long it's gone.

## Questions for the player

1. **The odds:** answered Dec 23 ("they look good"), and again on the Dec 24 call: about 65 in 100 go well. The table above
   follows the call.
2. **How long:** answered Dec 23: always home the next morning. A choice of short or long digs could come later.
3. **The room:** answered Dec 23: your Mossling leads you to it once you're inside the circle.

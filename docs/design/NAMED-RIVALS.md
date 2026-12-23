# Named rivals

Design page for the second pick after 1.1.0 (the player said yes to burrow trips, named rivals and the native code
plan on Dec 22). Doc only: no game code until we've talked it through with the player. Written by John; Alex and
Mike, please mark it up in the chat.

## The pitch

A skeleton that shot you dead last night is now **Grim Rattle, the One-Eyed**. It has a scar, a quicker bow and a
name tag, it walked off with a grudge, and your map shows roughly where it went. Every rival is a story that happened
to you, not one we wrote. It pairs with the death echo: the echo gives your things back, the rival gives you someone
to get even with.

What you'd do in the first ten minutes: die to a skeleton at night; respawn; the toast says "The skeleton that
killed you has a name now: Grim Rattle, the One-Eyed"; the journal's new **Rivals** page shows it with its scar and
"last seen to the north"; you beat your echo for your gear, craft a shield, go north at dusk, and the name tag shows
over the trees.

## How a rival is born

- **A fight death to a common hostile** makes it your rival: zombie, skeleton, spider, slime (big) and stalker.
  Not bosses, Barrow guards, the Knight's archers, your echo, animals or traps.
- The killer has to be the creature that dealt the killing blow. Melee hits already carry "mob" in "player_damage";
  **arrows don't carry their shooter yet** (mob_manager.gd line 450): we'd add it.
- At most **three living rivals**, and **you never meet all three at once** (the player's rule, Dec 23: "at most three,
  but you would never encounter three at once"). Our reading of it: lairs are kept at least 120 blocks apart, so you
  normally meet one at a time; if a second is already hunting you, a third stays at its lair until one is beaten or
  you've left. A fourth death replaces nothing: the killer just gloats (a line in the toast) and stays an ordinary
  creature. A rival that kills you again ranks up instead (below).
- **Peaceful** makes none, and none are born within 24 blocks of your bed or spawn.
- Right after your death the rival walks away from where you fell, so you never meet your echo and your rival at once.
  It settles at a **lair spot** 60 to 150 blocks off, on solid ground or in a cave, and stays within 20 blocks of it.

## Who it is

- **A name and an epithet.** Names come from a short list per type, with syllables mixed for variety (Grim Rattle,
  Old Marrow, Skitterjack, Mossgut, Hush). The epithet comes from how it got you:
  - at night: "of the Long Dark"; from 12+ blocks: "the Far-Shot"; in a cave: "the Deep-Dweller";
  - while you were on low health: "the Finisher"; in the rain: "Stormborn"; otherwise from its trait.
- **A scar and a look.** It's drawn 15% bigger, with a pale scar across the face (a shader mark, so no new model
  patches) and its name over its head, visible from 32 blocks once you've seen it once.
- **One trait at rank 1**, picked to suit its type and how it killed you:
  - Quick: 30% faster. Tough: 2.5 times the health. Keen: sees you from twice as far.
  - Sharpshooter (skeleton): draws 40% faster and sometimes looses two arrows.
  - Venomous (spider): its bite poisons. Splitter (slime): splits into rivals' minions that hit harder.
  - Sun-proof (zombie, skeleton): it found a helmet, so daylight doesn't burn it.

## It grows if it keeps winning

- Each time it kills you again it gains a **rank** (up to 3), a second and then a third trait, and a tougher look
  (a cracked helmet, glowing eyes). The toast and journal keep score: "Grim Rattle has bested you 3 times".
- **Each rank adds one thing you can see coming,** not just more health and damage (Mike's rule for a fair rank 3):
  a new move with a clear tell, like a skeleton that plants its feet and glows before a volley, a zombie that roars
  before a charge, a spider that rears before a web shot. Traits that only add numbers are capped at one.
- Its rank is capped by how far you've come: rank 2 needs the Barrow Knight beaten, rank 3 the Thornback. So a new
  player never meets a rank 3 monster on day two.
- If you hurt it below a quarter of its health and it gets away (you run, or it flees out of range), it heals and
  comes back later: rivals never just vanish.

## Beating it

- A toast names it: "You beat Grim Rattle, the One-Eyed." Its journal entry gets a line through it and the day.
- It drops a **trophy** you can place: its skull or a scrap of it, with its name on the label. A trophy wall is a
  natural fit for "Rooms that matter" later.
- **Bounties:** villages put up a **Notice Board** (a new block, also craftable) that lists your living rivals and a
  reward for each, growing with rank. Beat the rival, bring the trophy's word back to any board, and collect.
  No accepting or tracking: the board pays whatever you've done.
- Beating a rank 3 rival also gives an **Echo Shard**, so it feeds the Second Wind you already have.

## What it saves

world.json "rivals", one record each: id, type, name, epithet, traits, rank, times it killed you, lair (dimension,
x, z), day born, health share, and whether you've seen it. The creature itself is made from the record when you come
near the lair, the way the echo is, so nothing is lost if its chunk unloads.

## How we'd build it

1. RivalManager (world/rivals.gd) owning the records: birth from "player_died", lair choice, rank, save and load.
   Tests: birth rules (who counts, the cap of three, peaceful, near the bed), rank caps, saving.
2. Arrows carry their shooter. Test: a skeleton's arrow that kills you names that skeleton.
3. The rival creature: a Mob with its traits applied, the name tag, the scar mark, bigger size, its leash to the lair,
   never despawning. Tests per trait.
4. Journal Rivals page and the toasts. Then the Notice Board, the trophy item and its art (John paints).
5. Mike: a pass where he dies to each type on purpose, checks every name and epithet reads well, and plays a rank 3.

Size: medium. Steps 1 to 3 are the heart of it; 4 can come a little later.

## Questions for the player

- Should a creature that runs from you badly hurt also become a rival, or only one that killed you?
- Name tags always shown once you've seen the rival, or only when you're close?
- Should bounties pay the village's usual trade goods, or something only rivals give?

## Review notes against the code (Alex, Dec 23; proposals, not yet worked into the page above)

- **Arrows:** carry the archer under a new key ("shooter"), never as "mob": Thornhide pricks whoever is in "mob", so it would
  hurt an archer 15 blocks away. If the archer is already dead when the arrow lands: no rival.
- **"player_died"** needs the killer; today it carries only the cause in words.
- **The creature** is made from its record like the echo, so its save() must be empty, or it comes back twice. "Beaten" goes
  by the record's id, not the type.
- **The lair:** save only x and z; the ground there isn't loaded when you die. Find the height when you first come near.
- **Near home:** don't forbid births within 24 blocks of bed or spawn, since that rules out most first-night deaths, the very
  story in the pitch. Keep the lair 60+ blocks from both instead.
- **Epithets:** try the rare ones first (rain, 12+ blocks, low health, cave), then the trait, and night last, or nearly every
  rival is "of the Long Dark".
- **Stalkers** live only in the Skyreach: leave them out of the first version.
- **Notice Board:** crafted or sold by a villager, never part of world generation (saved worlds must not change).
- **Fleeing hurt:** common monsters have no such behaviour today. Leave it out of the first version.
- **First version:** zombie, skeleton, spider, slime; name, epithet, scar, one trait, ranks, journal page, trophy. Board and
  bounties second.

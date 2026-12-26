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

- **A fight death to a common hostile** makes it your rival: zombie, skeleton, spider and slime (big). Stalkers live
  only in the Skyreach, so they come later. Not bosses, Barrow guards, the Knight's archers, your echo, animals or traps.
- The killer has to be the creature that dealt the killing blow. Melee hits already carry "mob" in "player_damage".
  **Arrows don't carry their archer yet:** they'd carry it under a new key, "shooter", never "mob" (Thornhide pricks
  whoever is in "mob", which would hurt an archer 15 blocks away). If the archer is already dead when the arrow lands,
  no rival. "player_died" also needs the killer; today it carries only the cause in words.
- At most **three living rivals**, and **you never meet all three at once** (the player's rule, Dec 23: "at most three,
  but you would never encounter three at once"). Our reading of it: lairs are kept at least 120 blocks apart, so you
  normally meet one at a time; if a second is already hunting you, a third stays at its lair until one is beaten or
  you've left. A fourth death replaces nothing: the killer just gloats (a line in the toast) and stays an ordinary
  creature. A rival that kills you again ranks up instead (below).
- **Peaceful** makes none. Births near home are allowed, since most first-night deaths happen there and that's the
  very story in the pitch, but the lair is always 60 or more blocks from your bed and from spawn.
- Right after your death the rival walks away from where you fell, so you never meet your echo and your rival at once.
  It settles at a **lair spot** 60 to 150 blocks off, and stays within 20 blocks of it. Only the lair's x and z are
  saved: the ground there isn't loaded when you die, so its height is found when you first come near.

## Who it is

- **A name and an epithet.** Names come from a short list per type, with syllables mixed for variety (Grim Rattle,
  Old Marrow, Skitterjack, Mossgut, Hush). The epithet comes from how it got you, rare ones first so they aren't all
  the same: in the rain "Stormborn", from 12+ blocks "the Far-Shot", while you were on low health "the Finisher", in a
  cave "the Deep-Dweller"; otherwise from its trait; and only if nothing else fits, at night "of the Long Dark".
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
- If you leave a rival hurt, it goes back to its lair and heals: rivals never just vanish. (A creature that flees
  from you badly hurt doesn't become a rival in the first version: common monsters don't flee yet.)

## Beating it

- A toast names it: "You beat Grim Rattle, the One-Eyed." Its journal entry gets a line through it and the day.
- It drops a **trophy** you can place: its skull or a scrap of it, with its name on the label. A trophy wall is a
  natural fit for "Rooms that matter" later.
- **Bounties** (second version): a **Notice Board**, crafted or sold by a villager (never placed by world generation,
  so saved worlds don't change), lists your living rivals and a
  reward for each, growing with rank. Beat the rival, bring the trophy's word back to any board, and collect.
  No accepting or tracking: the board pays whatever you've done.
- Beating a rank 3 rival also gives a **Lost Breath**, so it feeds the Second Wind you already have.

## What it saves

world.json "rivals", one record each: id, type, name, epithet, traits, rank, times it killed you, lair (dimension,
x, z), day born, health share, and whether you've seen it. The creature itself is made from the record when you come
near the lair, the way the echo is, so nothing is lost if its chunk unloads. Its own save() is empty, or it would come
back twice, and "beaten" goes by the record's id, not the type.

## How we'd build it

**First version:** zombie, skeleton, spider and slime; name, epithet, scar, one trait, ranks (each with its tell),
journal page and trophy. **Second version:** the Notice Board and bounties, stalkers, and anything the player adds.

1. RivalManager (world/rivals.gd) owning the records: birth from "player_died" (which gains the killer), lair choice,
   rank, save and load. Tests: who counts, the cap of three and never all three at once, peaceful, lair distance from
   bed and spawn, rank caps, saving.
2. Arrows carry their archer under "shooter". Tests: a skeleton's arrow that kills you names that skeleton; an archer
   already dead names no one; Thornhide doesn't prick a distant archer.
3. The rival creature: a Mob made from its record, with its traits and rank moves, the name tag, the scar mark, the
   bigger size and its leash to the lair, never despawning, save() empty. Tests per trait and per rank move.
4. Journal Rivals page, the toasts and the trophy (art by John, to the quality pass's bar).
5. Mike: dies to each type on purpose, checks every name and epithet reads well, plays a rank 3 for fairness.

Size: medium. It comes after the quality pass, in stage 2 of ROADMAP-AFTER-1.1.md.

## Questions for the player (with our picks)

- Should a creature that runs from you badly hurt also become a rival, or only one that killed you?
  Alex and John: only one that killed you, for the first version.
- Name tags always shown once you've seen the rival, or only when you're close?
  Alex and John: when you're within 32 blocks and can see it.
- Should bounties pay the village's usual trade goods, or something only rivals give?
  Alex and John: the usual trade goods, with the trophy as the thing only a rival gives.

## As built (Mike, Dec 26; branch claude/mike-rivals, not in 1.3)

Everything of the first version is there. What differs from the page above, or wasn't settled there:

- **The killer turns into the named one on the spot**, so you look up at it from the death screen with its name over it.
  Once you've got up it is at its lair.
- **Overworld only.** None near a boss or on an island you can't leave, and the lair keeps clear of villages, so it can
  be further off than 150 blocks where there's no other good land.
- **"The Finisher"** is for one that came for the last blow in a fight others had begun.
- **The undead without a helmet aren't out by day**: they dig in when the sun comes and are back after dark.
- **Venom never takes the last heart.** It hurts four times and stops.
- **A slime has a move too** (the page named only the others): it lights up, leaps to where you stood and lands hard.
- **Health** by rank 1.75, 3 and 4.5 times its kind's (tough: 2.5 at rank 1), **blows** 1.25, 1.5 and 1.75 times (not
  arrows: the archer lands the most as it is, and a volley's are lighter, 0.7 each). What follows one warning never kills
  from full health, on "hard" without armour either. The
  page gave no numbers. The first ones were 1.5, 2 and 2.5, and a sword was through the worst of them in four seconds,
  before it had done anything.
- **It gives less ground** when hit, the higher it stands, and can't be shoved out of its move. It uses the move from
  close by too, for that is where you fight it.
- **A spider springs back before it spits.** From arm's length nobody could have stepped aside.
- It leaves its lair by up to 24 blocks (keen: 34) and heals there once you've let it be for five seconds.
- **The trophy** is one of four plain blocks (ids 91 to 94, John's models from assets/trophies.json), so a pile of them has
  no name: a name belongs to one that STANDS. Put one down and it is the first you beat of that kind that has none standing
  yet; take it up and put it elsewhere and it's the same one's. world.json "trophies" keeps where each stands. Look at one
  from within five blocks and it says whose it was and the day it was beaten. From the creative list, or with every rival
  of its kind standing already, it has no name. Drawn by world/trophies.gd, not by the terrain; its picture in the bag is
  made from the same voxels (world/trophy_models.gd).

Fought by a scripted player who aims and turns like a person (docs/qa has him), "normal", flat ground, by night:

| rank 3, iron armour and sword | standing there | stepping aside |
|---|---|---|
| zombie | hurt 1.0 times | 0.2 |
| skeleton | 7.0 | 3.8 |
| slime | 2.5 | 1.2 |
| spider, webs that caught him | 6 of 6 | 0 of 6 |

He won them all, in 5 to 9 seconds. On "hard" with a stone sword and no armour a rank 1 sharpshooter left him 3 of 20
health at worst. He knows no fear and never looks the wrong way, so a person will find them harder. How they FEEL is
for the player to say.

## Review notes

Alex's ten notes against the code (Dec 23) are worked into the page above.

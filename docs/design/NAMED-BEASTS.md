# Named beasts

For 1.4. The player chose this on 2026-12-27 ("Build named beasts") in place of named rivals (NAMED-RIVALS.md, built
but never merged). Mike builds it, Alex reviews, John has the words and the art.

## The idea

Every world has creatures with a name of their own, each at home in one place, from the day the world is made. Somewhere
past the hills lives **Old Gristle, the Unbroken**. You hear of it or walk into it, you fight it or you leave it alone, and
if you beat it, its trophy stands on your shelf with its name on it. The further from the start you go, the worse they get.

## The rule that decides everything

**A beast is what the seed made it, and nothing that happens in the game changes that.** Its kind, name, epithet, traits,
strength, look and home come from the world's seed and its place on the map, and from nothing else.

- Your death makes no beast, names none and changes none. It never remembers you, counts nothing and gains nothing.
- Beating a beast, a boss or anything else changes no other creature. **So the rivals' rank gate goes too** (rank 2 once
  the Barrow Knight is beaten, rank 3 after the Thornback): strength goes by distance only.
- No beast knows of another: no order among them, no gangs, no chief.
- It speaks no lines about you, and the journal and the death screen keep no score between you.

Two things are kept, and both are yours, not the beast's: which ones you have found, and the day you beat one (it is dead
then and never comes back, and nobody takes its place).

## Where and which

- The Overworld is cut into squares of 384 blocks; the seed says if one has a beast (about two in three), where in it, and
  all about it. One function, `beast_at(square)`, always gives the same answer, as Barrows.barrow_at does. Nothing is
  saved for a beast nobody has found.
- Homes: good_land() as it is (dry, level, no village within 80), 200 blocks or more from the world's start, and 120 or
  more apart. If a square has no good place after some tries, it has none.
- **Nothing in the land changes**: no block is generated for it, so worlds of every age and generation get them.
- Strength by how far the home is from the world's start: 1 under 700 blocks, 2 under 1600, 3 beyond. (Mike: play these
  numbers and move them if they feel wrong.)
- Kind: zombie, skeleton, spider, big slime. Traits: as many as its strength, by the old lists, at most one that is only
  a number. The epithet comes from a trait. **The ones that came from how you died go** (Stormborn, the Finisher, the
  Far-Shot, the Deep-Dweller); John may write some that come from the land it lives in.
- If you make your bed within 60 blocks of a home, that is your business; it still keeps to its leash.
- Peaceful: none.

## What is kept from the rivals

The creature (bigger, scar, name over it, leash, heals at home, digs in by day), the four moves with their warnings and
the rule that one warning never kills from full health, venom, the splitter, the web, the trophies with their names, the
Lost Breath from the strongest, a journal page, and the self-play part. The scar is its looks, by strength.

## What goes

The birth and everything for it: _on_player_died, born(), how_it_was(), _stole_it(), bested_by(), rank_cap(), _tell, the
killer's change on the spot (_in_place_of for it; the splitter's small ones still need it), "killer" in player_died and
"by" in Survival.damage/die if nothing else uses them, "It got you on day...", "has bested you". And the word "rival":
in the code, the texts, the files and the saves (`world.json "beasts"`: square -> {found: day, beaten: day}).

## How you hear of them

- The first time you see its name: a toast ("You have found Old Gristle, the Unbroken") and its place in the journal's
  **Named beasts** page: what it can do, its warning, and which way it lives from where you stand. Beaten: a line through it.
- A villager may tell you of the nearest one you haven't found, the way they tell of Barrows (Barrows.rumour). Second
  step, only if it stays small.

## How we build it

1. A NEW branch from the work branch, **claude/mike-beasts**, as fresh commits: copy the files over and rename. Don't
   merge claude/mike-rivals, so its history stays out of the game's.
2. Tests: the same seed gives the same beasts, another seed others; order of asking doesn't matter; distances hold; **after
   the player dies to one, and after a boss is beaten, every beast's data is exactly what it was**; found and beaten are
   saved; a beaten one stays gone; an old world opens and gets them; one never found writes nothing.
3. The self-play part becomes: go to the nearest home after dark, find it, beat it, fetch the trophy, set it down, read
   it, save, open again, it's still gone.
4. Both renderers, then Alex.

## As built (Mike, claude/mike-beasts)

- `godot/world/beasts.gd` (BeastManager: who lives where, what you know of them, bringing them out and putting them away)
  and `godot/entities/beast.gd` (the creature). `beast_at(sx, sz)` answers for a square from the seed alone, always from the
  Overworld's land, also while you're in the Skyreach or the Emberdeep. Its records are read-only in the engine: code that
  tried to change one would fail.
- The distances, the squares and the share are the page's. In four worlds: 128 to 148 beasts in 256 squares (sea and cliffs
  take some), the nearest 236 to 374 blocks from the start, about five within 700. Each world has a few of strength 1,
  some twenty of strength 2, and the rest far out.
- `world.json "beasts"`: "square x,z" → {told, found, beaten}, each a day. A beast you've never heard of writes nothing.
  Between its home and your leaving it, a hurt one isn't kept: come back later and it's whole.
- A villager tells of the nearest one within 640 blocks that you don't know of (when their Barrow is no news to you). It
  goes in the journal, and on the map as a circle 70 blocks wide each way whose middle is NOT its home: you still look for it.
  Once you've seen it, the circle is round its home. Without a village you find them by walking.
- The squares round you are worked out ahead on another thread (0.07 ms for most, up to 26 ms where it means planning a new
  village), so neither a step nor a talk waits for them.
- A splitter's small ones are born as the beast's own, stronger from the start. No ordinary creature is changed by anything.
- Many homes are in woods. A beast is put where its whole body fits (else the game pushes it up out of the branches), doesn't climb trees or hop up branches unless you're
  up there, and comes down when you do.
- Tried the way one comes to them (on foot, at night, other monsters about; a bot that fights at a person's pace), and in an
  arena. Strength 1 and 2: won in first gear (stone sword, no armour), 2 often narrowly. Strength 3 in first gear: a risk, and
  a venomous one mostly wins. In iron: every
  fight that stayed a fight was won, mostly at the cost of up to half of your health. So 700 and 1600 stay.
- About half of them are called after the land they live in (LAND, John's words), the others after their first trait.
- **Once 1.4 is out, the lists that the seed picks from (kinds, names, epithets, traits), their order and the numbers above
  are fixed:** a change gives every world other beasts, and a beaten one could be another. `test_beasts.gd` holds sixteen
  squares of one world for that.
- Play-test build: H puts the nearest one you don't know in the journal and on the map; again, ten at night.

## Looked for patents and look-alikes

2026-12-27, Alex. Not legal advice; none of us is a lawyer.
- **Warner Bros., US 10,926,179** ("nemesis characters"; expected to run to Aug 2036): claims read. The independent ones
  need an event between the player and a first creature that changes the parameters of a second one, shown to the player.
  The rule above leaves nothing of that kind.
- **US 11,660,540 and 12,201,908** (same family): claims NOT read. Their summaries speak of changing a creature's
  parameters after an event between it and the player (John's paraphrase). The rule above has none of that either.
  **2025/0108303** (pending): not read.
- A web search for a patent on seeded, named monsters with fixed homes and trophies found none. It was a web search, not a
  search of the patent office.
- Named single monsters are an old habit of the genre: Angband's uniques, Diablo II's unique monsters (random traits, own
  names) and super uniques (always at the same place). Ours use our own names, kinds, moves and looks.

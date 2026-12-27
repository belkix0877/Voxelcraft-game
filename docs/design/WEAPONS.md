# More guns (plan)

The long rifle is built (see "As built" at the end); the rest is a plan, and none of it is part of 1.3 or 1.4. It comes from the player's call on
2026-12-26 (about 11:30 AM their time), written down by John on their "Sure." to "Should I put that down as a weapons
plan for the team?" Speech on a call can be misheard, so anything below that rests on one word gets checked with the
player before it is built.


**Looked for patents and look-alikes** (John, Dec 27; a web search, not a search of a patent database, and no lawyer's view):
- Patents: searched for a game weapon that fires items from your pack with damage set by the item, and for crafted versus
  found-only weapons. Nothing came up that names these. A patent search proper has not been done.
- Look-alikes: a flintlock pistol and a musket are in Terraria, and Minecraft mods have muskets, flintlocks and blunderbusses
  (Musket Mod, Black Powder, Olden Guns and others). These are real-world kinds of gun, so the kind is free to use; our
  names, models and icons stay our own and copy none of theirs. Fallout's Junk Jet fires junk you carry: the blunderbuss's
  "loaded with a block" is near it, so ours stays a short-range spray whose block sets the damage, not a launcher of the
  item itself. The long rifle, the storm rifle and the ember cannon: nothing close found.

## What we have now

Three guns from the gunsmith bench (godot/assets/data/guns.json, docs/GUIDE.md): the **Sidearm** (12 rounds,
semi-automatic), the **Repeater** (30 rounds, automatic, needs aetherite) and the **Scattergun** (6 shells, a spread
of pellets). Rounds and Shells for ammo. At the bench: a scope, an extended magazine, a suppressor and a foregrip (the
Scattergun takes no scope). And the bow.

## What the player chose

1. **More guns, of different types.** ("Probably add more guns." "Different types.")
2. **Both realistic and fantasy.** Asked whether more realistic or more fantasy: "Probably both because there's already
   three types of weapons in the game already."
3. **The new guns are crafted; the more modern ones are only found.** "The weapons we are adding, they should be able to
   be crafted. And the more modern ones should only be found."
5. **The modern ones are today's Sidearm, Scattergun and Repeater.** Asked on the call whether the find-only ones are
   those three, with the idea to take out their recipes, hide them in ruins, vaults and boss loot, and let anyone who
   already has one keep it, the player: "Sure."
4. **The blunderbuss's damage depends on the block you load.** "And for different blocks you use inside the blunderbuss,
   there will be more than more the damage." Read as: the block decides the damage, and tougher blocks hit harder (told
   to the player on the call).

## Ideas the player agreed to as a whole, not one by one

Said on the call; the player answered "Sure." to writing them down as the plan. Each is ours to shape.

- **Grounded guns that fit Highloam's world:** crafted and old-school more than modern.
  - **Long rifle:** for picking off things at range.
  - **Flintlock pistol:** a one-shot that hits really hard but takes ages to reload.
  - **Blunderbuss:** sprays shot up close, and can fire scrap, so you load it with junk blocks. The block you load sets
    the damage (choice 4).
  - These two twists keep them apart from the Sidearm and the Scattergun. Asked "Should those two twists go into the
    weapons plan too?", the player: "Mm-hmm. Sure."
  - **Order:** the long rifle first, since it fills a real gap; the other two after it with their twists. Said on the
    call, player: "Sure."
- **Fantasy guns earned by exploring,** each from a place in the world:
  - **Storm rifle:** charged with the crystals that form on the storm peak in the Overworld's sky (docs/design/SKYSHIP.md,
    choice 6). The peak is the player's choice; the crystals there are ours to shape, so this gun waits on that page.
  - **Ember cannon:** from the Emberdeep; it sets things alight.
- **Later, for the sky:** a harpoon gun on the skyship, for storm creatures in the Overworld's sky (also tied to
  SKYSHIP.md).

## How it could fit (our proposal, for review)

- **The long rifle first.** It's the one thing we don't have: slow, one shot, hard-hitting, a scope that matters,
  for the skeleton you can't reach and the archer on a cliff. It also gives the Repeater's scope a real reason.
- **Every gun has its own job,** never a stronger copy of another. A gun that only does what one we have does already
  doesn't go in.
- **Where they come from:** the new guns are crafted (the player's choice 3). The grounded ones at the gunsmith bench.
  The fantasy ones need what only one place gives (a storm's crystal, an Emberdeep core), so the cool ones are earned by
  going there.
- **Ammo and attachments stay craftable.** Checked in recipes.json: Rounds and Shells and the four attachments are
  recipes of their own at the gunsmith bench, apart from the three guns' recipes, so taking out the guns' recipes leaves
  ammo craftable for guns you find. A test should hold that (tests/test_zz_weapons.gd already checks rounds from the
  bench).
- **The blunderbuss's loads:** dirt and sand weakest, then stone, then iron and harder; the block is used up as the
  shot. Each load's damage goes in one table so Mike can balance it.
- **Fire and blocks.** The ember cannon's fire follows the fire rules lightning already uses: it burns what burns, and
  rain puts it out.
- **Balance.** Mike's fighting tests (zombie, skeleton, spider, the bosses, Normal and Hard) run for every new gun before
  it goes in, as they did for the bow and the Sidearm.

## Open questions for the player (with our picks)

- **When the three modern guns stop being crafted.** Our proposal, told to the player and not answered yet: make the
  switch in the same update as the long rifle, so the gunsmith bench always has a gun to craft.
- **Are the storm rifle and ember cannon crafted from what you find?** The player wants the added guns craftable, and the
  call's idea was that they're earned by exploring. Our pick: both, crafted only from a part that one place gives.
- **How do old-school guns sit beside the ones we have?** The Sidearm and Repeater take suppressors and sights. Our pick:
  the old-school ones take their own fittings (a brass scope, a bayonet), not the modern ones, so each keeps its feel.
- **The storm rifle needs the storm peak's crystals.** If the crystals there change, the storm rifle needs another source.

## As built: the long rifle (Joe, Dec 27, for 1.5)

- **Numbers:** all in `godot/assets/data/guns.json` under LONG_RIFLE. Damage 18 (double on a head), 0.55 s after the shot and 2.2 s
  of reload, reach 120 blocks with nothing lost on the way ("far": 1). "spread" from the hip, "aimSpread" aimed and still,
  "sway" what walking adds, "zoom" for the iron sights and the scope.
- **It shoots Rounds,** so whoever finds a Repeater has ammo for it already.
- **Own fittings:** "fits" in guns.json names what it takes, now BRASS_SCOPE. Write "SCOPE" there and it takes the bench's
  modern one instead: that's the open question above, one word either way. No bayonet yet.
- **Named beasts** take a quarter from beyond their ground, from this as from everything else (Beast.SHRUG).
- **The switch** (a commit of its own, "The Sidearm, Scattergun and Repeater are only found now"; it waits for the player's word
  and can be left out whole): their recipes are gone; loot.json has them in ruins, temples, dungeons, crypts and vaults,
  mobs.json gives the Knight a Scattergun and the Tyrant a Repeater, the journal's Sidearm page asks for any of the three.
  Loot is rolled when a chest is first opened, so in an old world every chest nobody has opened can hold one.
- **Art and sound:** John's model (`tools/long_rifle_model.py` writes it into gun_models.json), icons from
  `tools/paint_rifle_icons.py`, sounds from `tools/build_rifle_sounds.py`.

## Not on this page

How the Overworld's sky and the ship play (docs/design/SKYSHIP.md) and multiplayer (docs/design/MULTIPLAYER.md).

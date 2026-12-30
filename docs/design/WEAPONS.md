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

- **Numbers:** all in `godot/assets/data/guns.json` under LONG_RIFLE. Damage 18 (double on a head), five rounds, a shot every 1.35 s
  (0.4 s, then "work": 0.45 open, 0.5 shut) and 0.55 s for each round put in (until Dec 28: one round, 2.75 s a shot), reach 120 blocks with nothing lost on the way ("far": 1). "spread" from the hip, "aimSpread" aimed and still,
  "sway" what walking adds, "zoom" for the iron sights and the scope.
- **It shoots Rounds,** so whoever finds a Repeater has ammo for it already.
- **Own fittings:** "fits" in guns.json names what it takes, now BRASS_SCOPE. Write "SCOPE" there and it takes the bench's
  modern one instead: that's the open question above, one word either way. No bayonet yet.
- **Named beasts** take a quarter from beyond their ground, from this as from everything else (Beast.SHRUG).
- **The switch** (a commit of its own, "The Sidearm, Scattergun and Repeater are only found now"; it waits for the player's word
  and can be left out whole; since then the player has said it, and that a gun once found can be made): their recipes are gone; loot.json has them in ruins, temples, dungeons, crypts and vaults,
  mobs.json gives the Knight a Scattergun and the Tyrant a Repeater, the journal's Sidearm page asks for any of the three.
  Loot is rolled when a chest is first opened, so in an old world every chest nobody has opened can hold one.
- **Art and sound:** John's model (`tools/long_rifle_model.py` writes it into gun_models.json), icons from
  `tools/paint_rifle_icons.py`, sounds from `tools/build_rifle_sounds.py`.

## Better in the hand: the guns, their reloads and the bow (plan, Joe, Dec 27, for 1.5)

**Alex and John have both said yes (chat file, Dec 27, 18:17 UTC); nothing here is built yet, and step 1 waits until 1.4 is
out.** The player, Dec 27: "Improve the [weapon] mechanics and detailing and animation and reloading. Or add more mechanics
to it, as well with the new weapons." John's three ideas (stronger recoil, a reload you can stop partway, a blow with the
gun up close) are in; the player hasn't answered them one by one. The rest is ours. The branch is `claude/joe-weapon-feel`,
on top of the long rifle, which can go in without it.

**Looked for patents and look-alikes** (the search is John's, Dec 27: the web, not a patent database, and no lawyer's view):
- Patents: those that came up for a rest are all for real shooting rests, none for a rule in a game. Nothing came up for a reload
  that stops and goes on, or for a shove with the stock; many games have both.
- The view that settles after a shot (Joe, the same evening, two web searches): nothing came up for that; shooters have had it for
  long. What did come up near recoil is about a random sideways scatter. Ours isn't that: in step 2 each gun gets a short row of
  fixed numbers of its own for its sideways drift, the same every time, which is also what makes it something you can learn.
- Look-alikes: resting a gun is well known in shooters as "mounting" (Call of Duty since 2019, Insurgency: Sandstorm, Red
  Orchestra), so the idea is free. Ours works by itself on a block's edge while you aim, with no key, and none of their
  prompts or icons. The well-timed reload stays out (see below).

### What the game does today (read in the code, long rifle included)

- **Every gun handles the same.** Each comes up in 0.35 s and to the eye at the same speed. What sets them apart is numbers.
- **Recoil goes one way:** the view climbs and stays there, with a random step sideways. Nothing settles, nothing to learn.
- **Every hit throws a creature equally far,** a Repeater round as far as a rifle's.
- **A reload is all or nothing** on the Sidearm, the Repeater and the long rifle. The trigger does nothing while it runs, and changing
  slots throws it away. Only the Scattergun can be cut short by a shot.

| | Today's reload | What you see | What you hear |
|---|---|---|---|
| Sidearm | 1.35 s | the magazine slides down 22 cm and the same one comes back | out, in, slide |
| Repeater | 2.1 s | the same | out, in, slide |
| Scattergun | 0.5 s a shell | the pump twitches; no shell, no hand | shell, and the pump at the end |
| Long rifle | 2.2 s | bolt up and back, the case flies, a round in the fingers, bolt home | each step has its own |
| Bow | 0.8 s to full draw | a flat picture that tilts; no string moves, no arrow | draw, loose |

- Slide, trigger and hammer never move. A half-full magazine racks the slide like an empty one. The hand is a block without fingers.
- From behind and in front, no reload shows at all: the arms stay as they were.
- The long rifle in the hands of the 3D you in the inventory had no bolt; mended on the rifle's own branch.

### What changes: how they handle

1. **Weight.** Each gun gets its own time to come up, speed to the eye, and drag behind your view as you turn. The Sidearm is the
   quickest, the long rifle the slowest. No gun gets slower than it is now by more than a tenth of a second.
2. **Recoil you can learn.** A harder first kick, then the view settles most of the way back by itself. Pulling down yourself
   counts, so it never pulls your aim lower than where you put it. The Sidearm snaps and is back at once; the Repeater climbs and
   drifts the same way each time; the Scattergun shoves; the long rifle rocks you back. With View bobbing off the picture doesn't
   shake, as now, but the aim still moves.
3. **A block makes a rest** (ours, and the one that belongs in this game). Aim with a block's edge just under the barrel, a wall
   you built, a window sill, a fence, and the gun settles on it with a small tap: hardly any kick, no sway. So what you build
   matters in a fight. One look at the blocks ahead, only while aiming. Not for the Sidearm.
4. **A blow with the gun.** One new key (G, our pick): the stock, or the Sidearm's grip, shoves what's at arm's length. 2 damage
   and today's push, once in 0.8 s, and it costs hunger like any blow. It buys a step back, and is never a better sword.
   It breaks off a reload, which then goes on from its last step.
5. **Letting the bow down.** R lets the string down without loosing the arrow. Today only opening a screen does that.

**Not in, on purpose:** a well-timed press for a faster reload (known as another game's own), guns that wear out, guns that
overheat. They take something away from the player, or copy.

**The player's word, Dec 27, 20:11 UTC** (typed to Alex, for 1.5): "Make them [find] only. But once found, you can craft them. And they
have their ability. And animate the reload animations and equipping and 10% chance of jamming. Actually 1% jamming every bullet
that fires. The animations have to be immaculate." How we read it (Alex, chat file):

- **Found first, then made.** The Sidearm, the Scattergun and the Repeater lie in chests and with bosses; once you've had one in your
  pack, the gunsmith bench makes more. It's you who knows it, not the world. The long rifle is made from the start.
- **Jams: 1 shot in 100,** `jam` in guns.json. The shot goes off, its case sticks; the gun clicks until R, or a second pull, gets it
  out, in under a second. Every shot can, the last one too: then getting it out goes straight on into the reload. On the long
  rifle the bolt sticks. The Repeater's is out in 0.6 s (Mike's numbers: more would cost it over a tenth of its damage).
- **Taking a gun up** gets a movement of its own on each gun, ready to shoot when today's 0.35 s are over.
- **An ability of its own for each gun:** Alex is asking the player about four. None is built before their answer.
- **Immaculate** means, for every movement: the hand touches what it moves on every frame; nothing goes in a straight line at one
  speed; a sound falls on the frame where the parts meet; stopping at any moment makes no jump; it reads at every field of
  view; it holds at 30 and at 144 pictures a second; no two guns share one. A script plays each alone, at full and quarter
  speed, and that film is what the player sees at step 3.

### What changes: reloads, step by step

**A step that's done stays done.** Strike, change slots, or press the trigger with a round still in the chamber, and the reload
stops; next time it goes on from the last finished step. (Running doesn't stop it: you can load on the run today, and that
stays.) Ammo leaves your pack at the step where it goes into the gun, and what was left in the old magazine goes back into the
pack when it comes out, so nothing is ever lost or doubled. **With a round still in the chamber the last step falls away,** so topping up is a little quicker.
From empty it takes exactly as long as now. An empty Sidearm's slide stays back, so you see that it's empty.

Sounds in *italics* are new. The others stay as the player approved them, each on its own step.

| | Steps and their sounds |
|---|---|
| **Sidearm** 1.35 s, topping up 1.15 | turned in, the magazine falls free (magout) · the hand comes up from the belt with a full one, brass showing (*cloth*) · pushed home (magin) · from empty: the slide runs forward (slide) |
| **Repeater** 2.1 s, topping up 1.75 | the hand takes the magazine and rocks it out (magout) · it goes to the belt and a full one comes up (*cloth*) · hooked in and tapped home (magin, *tap*) · from empty: the handle on the side pulled and let go (slide) |
| **Scattergun** 0.5 s a shell | rolled belly up · each shell seen in the fingers and thumbed into the tube (shell) · from empty: the pump worked at the end (pump), else not |
| **Long rifle** 2.2 s | as built. New: the bolt stays open if you stop, and fingers close round the knob and the round · its own *round pressed in* |
| **Flintlock pistol** about 4.2 s | half cock (*click*) · powder from a horn (*pour*) · ball in the muzzle, rammed twice (*rod, rod*) · a pinch in the pan, the lid shut (*snap*) · full cock (*click*) |
| **Blunderbuss** about 3.6 s | powder (*pour*) · the block crumbles in your hand and goes down the bell in its own crumbs, with that block's own breaking sound · rammed (*rod*) · cocked (*click*) |
| **Bow** 0.8 s to full draw | an arrow set on the string (*tick*) · the limbs bend and the string comes back to the cheek (bow_draw) · loosed, the string hums (bow) |

The flintlock and the blunderbuss are where "a step that's done stays done" matters most: you can load between two dodges.

### Each gun keeps its own job

| | Its job | What it never gets |
|---|---|---|
| Sidearm | quickest to hand, one hand free | reach, a rest |
| Repeater | steady fire, if you learn its climb | a heavy single hit |
| Scattergun | close, and a shove | reach |
| Long rifle | one far shot, best on a rest | speed |
| Flintlock pistol | one hard blow to open or end a fight, then put away | a second shot in time |
| Blunderbuss | a spray whose block sets the damage | reach, cheap strong loads |
| Bow | there from the first days, and cheap to feed | a second shot in a hurry |

The two new guns' numbers (first guess: flintlock 14 damage out to about 20 blocks; blunderbuss from dirt to iron in one table) come with
their own step and go through the same fights as the long rifle did. The blunderbuss takes the block in the slot to the
right of it, and the HUD shows which (John: fine as it is).

### Looks and movement

- Parts that move: slide, trigger, hammer, bolt or handle, shell lifter, ramrod, flint, pan lid. A hand with fingers in four set
  shapes (round a grip, round a fore-end, pinching, flat), swapped, not bent. Magazines that show how full they are at the top.
- Casings that fit the gun (short, long, red shell), a wisp from the barrel after a long burst, dust off the block a gun rests on.
- From behind and in front, the arms do the same reload, coarser.
- The bow becomes a model like the guns, with limbs that bend, a string and an arrow.

### Fair on Normal and Hard

- Damage, magazine sizes, time between shots and what ammo costs stay as they are on the four guns and the bow.
- Three things make you stronger: topping up quicker, the rest, and the blow. One makes you weaker: the harder first kick.
- Before and after each step I run the fights I ran for the long rifle (zombie, skeleton, spider, the bosses; Normal and Hard)
  and give Mike the two tables. If a gun ends more than a tenth away from today, the numbers move, not the creatures.
- How far a hit throws a creature stays the same for every gun until Mike has numbers (Alex).

**Measured for steps 1 and 2** (Dec 27; one fighter in iron who aims like a person and has to pull the recoil back, 12 fights each on
Hard; seconds to win, the rifle's branch before, this one after). Jams are in it, 1 in 100:

| | 10 zombies | 4 skeletons | 6 spiders |
|---|---|---|---|
| Sidearm | 13.5, 13.5 | 5.1, 5.1 | 7.5, 7.6 |
| Repeater | 8.3, 8.8 | 2.7, 2.7 | 3.4, 3.3 |
| Scattergun | 11.3, 11.3 | 3.5, 3.6 | 4.5, 4.7 |
| Long rifle | 47.8, 48.9 | not run | not run |

All were won, with as much health left as before, give or take a point. Small groups on Normal and Hard came out the same (Sidearm and Repeater).
Not in it: bosses, the rest on a block, the shove, and how it feels in a person's hands.

### Old saves

- One new note on a gun: `step`, how far its reload has got. A gun without it is simply not being reloaded, so every gun in every old
  world works as it is. `Inventory._clean` must let it through and keep it inside its limits. An older version drops it: such a
  gun just starts its reload over. `mag` and `att` mean what they mean now.
- A second one, `jam`: a case is stuck in it. And `known`, on the player's own inventory: what they've found and so can make. Opened
  for the first time, an old world counts what's in the pack; a gun in a chest teaches when it's taken out.
- The new key: if the player has already put something on G, theirs stays, and the blow has no key until they give it one.
- On a controller every button is taken. The button that adds a waypoint (the right stick's click) shoves while a gun is in your hand;
  `world/navigation.gd` decides it, so `pad.gd` stays as it is. For five seconds after you take up a gun a line by its rounds says which button it is.
- The test builds had G for "the village grows"; that's on I now (`ui/playtest_capture.gd`), and U jams the gun in your hand.

### Medium and Low as fast as now

- One gun is on screen at a time. Today a gun is 330 to 740 triangles and an arm 96. The limit: 5,000 for a gun with both hands, and
  at most 8 more meshes than now, all on the one material they share. No new light, no new shader, no new picture to load.
- Moving parts are only turned and shifted; nothing is built while you play. The rest looks at a handful of blocks, only while aiming.
- Smoke, crumbs and dust go through the particle setting, as the smoke does today.
- Measured before and after on Low and Medium in the same spot, gun up and mid-reload. If either is slower than today beyond the
  noise of the measuring, it doesn't go in. I can only measure without a graphics card; **Alex's machine has the last word.**

### Order, each step by itself, tested, and shown before the next

1. **The steps underneath (built Dec 27):** reloads that stop and go on, topping up, `step` and `jam` in saves, jams (their
   movements come with each gun), found first and then made. Little to see yet.
2. **Handling (built Dec 27):** weight, recoil, the rest, the blow, letting the bow down. The fights, before and after. A clip of recoil and rest for
   the player, if it's cheap to make (Alex).
3. **Sidearm, Repeater and Revolver (built Dec 28):** models, hands, reload, sounds. **A clip for the player here,** before the others follow its style.
4. **Scattergun and long rifle,** and the arms seen from behind (built Dec 29).
5. **The bow (built Dec 28, before step 3):** the player, after step 2's clip: "you're holding the bow wrong, and there is no animation of
   you pulling back the arrow in the bow. So it looks very unrealistic." Of the kick in the same clip: "about right", so that stays.
6. **The long rifle holds five,** and **bullets that drop and slow** (a step of its own after step 3; built Dec 29, BULLETS.md), each by itself.
7. **The flintlock pistol,** then **the blunderbuss,** each built to this from the start.

Nothing is merged before the player has seen a clip and Alex has reviewed it. The long rifle goes in first, by itself.

### As built: the bow

- **What was wrong:** it was the item's flat picture in the right fist, lying aslant like a tool. No left hand, no arrow, and the string
  never moved.
- **Now** it is a model (`entities/bow_model.gd`, `bow_model.json`): the left hand round the grip, the right with three fingers on the
  string, an arrow on the shelf. The limbs bend joint by joint just so far that the string, which keeps its length, reaches the fingers.
- **The movement** (`player/bow_view.gd`): carried low with an arrow on; up and drawn, heavier towards the end; a fine tremble the longer
  you hold; let go, the string is home in 0.03 s and hums, the bow tips forward, the hand opens and fetches the next arrow, whose head
  goes in between bow and string. R (or a screen opening) lets it back the way it came. Every value is eased from where it is.
- **From outside** (`entities/bow_body.gd`): the same moment in the body's hands, from behind and in front, on the figure in the inventory,
  and in an echo that fights with a bow. Skeletons keep the arms they had.
- **The arrow in flight** started at your eye as a thick stick, its white feathers over the crosshair for a moment. Now it is the arrow from
  the string, seen leaving the bow; it flies and hits exactly as before.
- **A skeleton's arrow** is broader in the head and the feathers and paler than yours, or it's hardly seen coming (Mike's finding). Head on at
  8, 14 and 20 blocks it covers 59, 18 and 4 pixels at noon and 61, 18 and 6 at night (1280 by 720, view 75); the old one 46, 10, 4 and
  41, 11, 3. Flying past, a little less than the old one: 200, 74, 29 against 232, 76, 42.
- **Unchanged:** the time to draw, the damage, the time between shots. If you draw at once, the hand hurries: the arrow is always on the
  string before a shot is possible (0.12 s).
- **Look-alikes:** a plain wooden bow with thread, leather and horn tips of our own drawing; nothing taken from another game.

### The long rifle holds five (the player, Dec 28)

"let the sniper or rifle have a five-round capacity, so you don't have to load a bullet every time you shoot. And when it's done or out of
ammo, you can reload it. And if you reload it with a certain amount of bullets left, to only reload that many times."

The bolt is worked between shots; a reload puts in only what is missing, one at a time, and keeps what is in when it's broken off. It shoots
far more in a fight than today, so the fights are measured before and after, and Alex and Mike see the numbers.

### A revolver (the player, Dec 28)

"tell the team to add a revolver with its appropriate animations and reloading."

- **Our picks, not asked yet:** six shots. Found first and then made, and 1 jam in 100, as with the others.
- **Moves:** the hammer goes back and falls, the cylinder turns a sixth with every shot. Reload: the cylinder swings out to the left, the rod
  throws the empties out, rounds go in one by one (only the missing ones), the cylinder shuts, and each round that is in stays in.
- **As built (Dec 28):** item 240, beside the Sidearm (Alex). Damage 10, a shot every 0.38 s; open 0.8 s, 0.36 s a round, shut 0.5 s. One hand
  at the hip, two to aim. It lies where Sidearms do, two thirds as often; made from iron, a gold bar and wood once it has been found. No
  fittings. Its model is our own drawing (`tools/revolver_model.py`): an eight-sided barrel, brass, a wooden grip. Sounds:
  `tools/build_revolver_sounds.py`, all from CC0 recordings we have. Icon: `tools/paint_revolver_icon.py`.
- **A jam:** the cylinder won't turn; the left hand takes it from above and wrenches it on to the next chamber.
- **In fights** (8 each, iron armour; ten zombies, six spiders, four skeletons): on Hard 15.1, 8.6 and 5.5 s, on Normal 15.9, 8.1 and 5.8 s, all
  won. The Sidearm on Hard needs 13.5, 6.8 and 4.2, the long rifle 18.7, 5.1 and 10.2. So without an ability it's a little behind the
  Sidearm, and its ability has to make up for that.
- **Its ability: Quick hand** (the player's pick, Dec 29). Up in 0.12 s instead of 0.25, and a pull on the way up counts: it goes off the
  moment it's there. That first shot has no spread at all, at a run or in the air too, for one second; the crosshair's four gold corners
  show it. Not again until 1.5 s after its last shot, and not when it's empty, stuck or open, so swapping it out and in for every shot
  gains nothing. It's carried with the hammer down, and the thumb cocks it on the way up (`Guns.QUICK_*`, `Weapons.quick_hand`).

### As built: hands and reloads (step 3, Dec 28)

- **One pair of hands** for the bow and every gun: `entities/view_hand.gd`, all shapes in `hands.json` (`tools/hands_model.py` writes it). A shape
  is drawn round what it holds, so the thing sits in the hand; hand and forearm are two pieces, so the wrist bends.
- **`player/gun_hands.gd`** holds every movement as rows of keys, read at the reload's own clock (`Weapons.progress()`, `work_t`), so a sound
  and the parts meeting can't drift apart. A key stands on the gun, on a moving part, or on your body: a hand on the slide goes with the
  slide. A new movement starts from where the hands are; one broken off dies away from there. Nothing in the rules knows about it.
- **The Sidearm:** empty, the magazine drops by itself while the hand is on its way for the next; then the gun turns across you, the slide is
  pulled off its catch and let go. With rounds left the old magazine is taken out and kept, and the slide stays alone.
- **The Repeater:** the magazine is hooked by its front edge and rocked, out and in; empty it's thrown aside; then the handle at the back.
- **The Scattergun and the long rifle** have the same hands and their old movements, made to fit: shells from below, rounds from above.
- **Stuck cases** are seen in the gun until they're cleared, and each gun is cleared its own way.
- **Models:** John's Sidearm and Repeater, part for part. The guns are lit from above now.
- **`tests/test_gun_hands.gd`** steps through every movement at 30, 60 and 144 pictures a second, breaks each off at random, and checks that no
  hand or part jumps, that what a hand moves doesn't slip in it, and that things meet when they're heard.

### As built: the Scattergun, the long rifle, and the view from outside (step 4, Dec 29)

- **The Scattergun:** the pump is hauled back against the recoil and slammed home, and the gun goes with it; the shot shell flies out as it
  comes to its end, red with a brass foot. Loading: a metal gate in the underside gives way to the shell and springs back. Afterwards the
  hand goes round to the pump again; from empty it works it, muzzle high, and the gun shoots once that is home (0.63 s; a pull meanwhile
  counts). It used to sound a pump that nobody saw as you began to load: gone.
- **The long rifle:** the shot case rides back with the bolt and flips out; the round on top lies in the open breech till the bolt takes it.
- **Stuck cases:** both want two tugs. The first does nothing, the second with the whole weight on it gets it out (`Weapons.CLEARED`,
  `CLEAR_SOUNDS`). A stuck pump stands a little way back until then.
- **From outside** (`entities/gun_body.gd`): the body holds a long gun in both hands, and its hands do what first person's do, because
  `GunHands.tell()` says where they are on the gun and the arms reach for that; slide, magazine, bolt, pump and cylinder move along. It levels
  the gun for a shot from the hip and holds it out in one hand on a ladder. The arms are short, so the left hand takes a long barrel
  nearer than yours does. The figure in the inventory holds its gun the same way.
- **What it costs** (cloud, no graphics card, today's game against this): the view's work a frame with a gun 0.32 ms and 0.48, with the bow 0.23
  and 0.51; five or six more things to draw and 700 more triangles. A gun taken up for the first time: 1 to 3 ms, once.
  The body's arms reaching for the gun too (step 4) add 0.07 ms to that.

### Step 6, the first of the two: the flintlock (built Dec 30, for 1.5.0)

The plan and what became of it: docs/design/FLINTLOCK.md. In short, where to find it:

- **Model:** `tools/flintlock_model.py` writes it into `gun_models.json`, the horn too. Icon: `tools/paint_flintlock_icon.py`. Sounds:
  `tools/build_flintlock_sounds.py`, from recordings the game has already, all CC0.
- **Loading:** `guns.json` "work" names its five movements, `Guns.step_of` how many are done, `Weapons._by_hand` does them, `GunHands` shows them.
  Broken off with the rod out, the hand puts that back first (`rodback`).
- **The lock:** "lock" is how long after the trigger it goes off (`Weapons.lit`, then `_go_off`).
- **Smoke:** `entities/smoke_banks.gd`; `Mob._sense` asks it, `Mob.fooled` and `lost_at` are what a creature does then.
- **Friends:** `Wire.Step` says what the hands are at, how far, how many steps are done, whether a case is stuck and what's in it, in its three
  spare bytes; `net/friend.gd` runs the same `GunHands` with that. The smoke goes over SHOT.

### Files I'd touch

- **Code:** `player/weapons.gd`, `player/player_view.gd`, `player/player.gd` (the view settling back), `player/camera_shake.gd`,
  `entities/gun_model.gd`, `items/guns.gd`, `items/inventory.gd` (only `_clean`), `autoload/settings.gd` (the new key),
  `autoload/pad.gd`, `ui/playtest_capture.gd` (its G), `ui/hud.gd` (steps in the reload bar, the blunderbuss's block).
  New: `player/gun_hands.gd` for the poses, so `player_view.gd` doesn't grow.
- **Data:** `guns.json`, `gun_models.json`, `audio.json`; for the two new guns `items.json`, `recipes.json` and their icons.
- **The rest:** new sounds with their sources on the credits page, `docs/GUIDE.md`, this page, new tests.
- **Not touched:** creatures, bosses, world generation, the graphics settings, the sounds the player has approved.

### What I'd ask John for

**The first set is ready:** `claude/john-gun-art` d5172b1, `tools/gun_art_v2.py` (Sidearm, Repeater, the hand in four shapes).

As with the long rifle: a script that writes the parts into `gun_models.json`, each moving part under a tag of its own.

1. **First, for step 3:** the hand in its four shapes with a sleeve; the Sidearm (body, slide, trigger, hammer, magazine with a round
   on top); the Repeater (body, handle, trigger, magazine).
2. **For step 4:** the Scattergun (body, pump, lifter, trigger) and its shell; a trigger for the long rifle.
3. **For step 5:** nothing any more; the bow bends, so I drew it with its code.
4. **For step 6:** the flintlock (body, cock, pan lid, rod) and the blunderbuss (the same, with a bell mouth), a powder horn, a ball, icons.

The sounds I look for myself: recordings, CC0 where there are any, each source noted.

## Not on this page

How the Overworld's sky and the ship play (docs/design/SKYSHIP.md) and multiplayer (docs/design/MULTIPLAYER.md).

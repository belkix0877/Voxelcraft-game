# The flintlock pistol (plan, Joe, Dec 29; built Dec 30, for 1.5.0)

The player said yes on Dec 29. What is built differs from the plan only where "As built" says so. It grows from WEAPONS.md: "a one-shot that hits
really hard but takes ages to reload", agreed on the call, and made at the bench, as the player wants the older guns to be.

**In short:** one shot that drops a zombie, then over four seconds of loading by hand. The shot leaves a thick bank of smoke, and nothing sees
you through it. You shoot, step aside, and they've lost you.

## What it does

- **One shot, the hardest close by:** 20 damage to 12 blocks (a zombie has 20), half of that at 25, a head counts double. The long rifle does 18,
  the Revolver 10. Past 25 blocks the ball drops fast (BULLETS.md: about 130 blocks a second, sights set for 12). John's first guess was 14; the
  fights decide.
- **What only it can do, SMOKE:** a bank about three blocks wide hangs where you fired for four seconds; the wind carries it, rain thins it.
  A creature whose view crosses it doesn't see you. A skeleton lowers its bow; a zombie goes to where it saw you last. If you
  stay in line behind it and shoot again, they know. Bosses and named beasts aren't fooled. No other gun hides you.
- **Loading, 4.2 s, by hand:** half cock · powder from a horn · the ball, rammed twice · a pinch in the pan, lid shut · full cock. A step that's
  done stays done, so you load between two dodges. It loads Rounds, one a shot; the powder is only shown.
- **When it fails** (1 in 100, like every gun): a flash in the pan and no shot. Fresh powder in the pan, 0.8 s, and it's ready.
- **Under water** it doesn't fire. Rain doesn't matter: the pan has a lid.
- **Its place:** in the other pocket. It opens a fight or gets you out of one. It's no Revolver: six quick rounds there, one heavy ball here.
- **Made** at the gunsmith bench from the first day: two iron, one plank, one gold (to settle with Alex, so that it clashes with nothing).

## How it would be built, in order, each shown before the next

1. **Model, hands, loading, sounds** (John's drawing: body, cock, pan lid, rod, horn, ball), with the shared hands all guns have. The lid opens
   as the flint strikes, a flash in the pan, then the shot, 0.05 s later: near enough to feel at once. **A film for the player.**
2. **The smoke.** One list of at most four banks, each a place, a size and an age. A creature looks for you four times a second already
   (`Mob._line_of_sight`); only then, and only while a bank hangs, one more sum each. Drawn as some twenty soft puffs of the kind the guns
   have, fewer on Low, yet as thick to a creature on every setting. Not in your own way: it thins in front of your eyes first.
3. **Fights** before and after with Mike's rig, Normal and Hard: pistol then Sidearm against the Sidearm alone. If the pair wins more than a tenth
   sooner, its damage goes down, not the creatures' up.

**Cost on Medium:** nothing without smoke; with it I'd allow 0.1 ms and one more thing to draw. **Size:** about as much work as the Revolver.

## As built

- **A stuck creature's way:** as Alex put it, neither only lost from sight nor forgotten at once. It walks to where it saw you last, strikes nothing
  there, and forgets you if you aren't there, or after five seconds. Nearer than two blocks it sees you anyway.
- **Fresh powder in the pan** takes 1.0 s, not 0.8: the hand has to come from your belt.
- **Fights** (Mike's rig, 36 of each, Normal and Hard, two zombies, and two with a skeleton): a pistol shot and then the Sidearm won 21 % sooner than the
  Sidearm alone. Less damage would have had to go down to 13, and it wouldn't kill a zombie any more. So the damage stays, and the kick costs time
  instead: what you take up right after the shot comes up 0.4 s later ("away"). Now it's 10 % sooner on average, 6 to 16.
- **What it costs** (cloud, no graphics card, Medium): the view 0.79 ms a frame, as with the Sidearm or the Revolver; a bank of smoke 0.02 ms, four 0.06,
  and one more thing to draw.
- **At night** the smoke is paler than what stands about, and so is every gun's: muzzle smoke used to shine in the dark.
- **Against a wall** the smoke stays on your side of it; under a roof neither wind nor rain gets at it. In heavy rain it lasts 2.6 s.
- **Held in one hand**, aimed too, and drawn across from the left: no other gun is. Aimed, it's canted ("ads_turn" in its model, `GunModel.at_eye`), so you
  look along the barrel and not at the back of the lock, and its front sight stands at the crosshair. Others see it held out at arm's length, below your eyes.
- **With friends:** the host keeps the smoke its creatures look through, a guest's too. From a guest it takes only which way the smoke went;
  where they stand it knows itself. A guest's shot needs a flintlock and uses up a round there and then, and what the ball hits costs none
  again; a ball that's rammed down is counted as theirs. Three smokes in hand, one more every two seconds, so two pistols hide them twice.
- **Aside or back:** a step aside and a creature has you again in under a second, for you've left the smoke's shadow. Straight back it lasts.
- **The shot's sound** was made 2 to 3 dB louder and harder on the player's word (Dec 30), with a low knock under it.

## Patents and look-alikes

A web search on Dec 29, two questions, not a search of a patent database, and no lawyer's view.

- **Patents:** nothing came up for a shot whose smoke hides the player from the game's creatures. Hiding in smoke itself is old and
  common in shooters (smoke grenades).
- **Look-alikes:** flintlocks, muskets and powder horns are in Terraria and many Minecraft mods (Musket Mod, Black Powder, Flint'n'Powder,
  Colonial Arms). The kind of gun is history and free to use; our model, name, icon and movements are our own and copy none of theirs. I haven't
  looked into each mod for one whose smoke hides you.

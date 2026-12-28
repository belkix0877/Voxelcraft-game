# The Cinder Tyrant shuts his plates (for 1.5, waits for the player's yes)

**Why.** A Repeater (found in about one Barrow vault in five) skipped the fight: in half of my fights he was dead after 14 to
17 s and had only thrown fireballs. More health would have hit the slow weapons hardest.

**What.** At two thirds and at one third of his health he roars and his basalt plates close for 4 s:
- The magma goes dark, edges first, and his arms fold across his chest. Shots spark off (15% gets in, a dull ring of metal).
- He can't throw. He calls his imps at once, rises and slams.
- **A blade gets in between the plates** and counts in full: a sword only reaches him round a slam.
- He springs open with a flare and a burst of embers. He then stays open for 4 s at least, so one burst past both marks
  shuts him once, and the second time waits.
- Saved with the plates shut, he's open when you come back. A Tyrant from an older save keeps the marks still ahead of him.

All in entities/boss_tyrant.gd; the look is `closed` and `flare`, read by mob_model.gd, and `cooled` in mob.gdshader. Sounds: two
we have, lower ("metal", "fireball"), until the player has heard new ones.

**Looked for patents and look-alikes** (two web searches, Dec 28; no patent database, no lawyer's view): bosses that turn blows
aside for a while at a mark of their health are common to the whole genre. Found no magma giant that closes its plates and goes dark.

**Measured** (tests/test_boss.gd holds the rules; fights by a script, normal, iron armour, an even floor, 10 each; the numbers
compare, they don't say how a person fares):

| | before | now |
|---|---|---|
| Repeater | 10 won, 14 to 45 s and one 174 s; four without a slam | 10 won, 19 to 52 s; two slams at least |
| Iron sword | 8 won, 79 s | 7 won, 103 s (one of the three wasn't over in 5 min) |
| Long rifle | 5 of 8 won, the other three not over in 5 min | 9 of 10 won, one died |
| Bow | 3 of 5 won, the other two not over in 5 min | 5 of 7 won, the other two not over in 5 min |

So the slow weapons don't pay for the Repeater. (Rifle and bow fights stopped when their time was up, not at ten.)

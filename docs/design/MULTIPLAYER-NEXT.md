# Multiplayer, what comes next (A and B are built)

Written by Alex on 2026-12-30, from the code of claude/multiplayer 8bf2d8c. Two big pieces of work. The player said yes to A first.

**Looked for patents and look-alikes:** on 2026-12-30, by web search only, not by a lawyer. Every patent site refused our tools, so
titles and summaries were read and **no claims**. This list goes to the lawyer before multiplayer is sold.

- **A.** Nothing found that describes a group that has to gather at a portal and goes through together. Nearest: US 8,869,044 (Disney,
  moving a player to another player's place across worlds and servers; read about at https://www.patentarcade.com/?p=6736), which
  isn't what we do.
- **B.** There is a lot in this field. Nearest: US 8,449,398, 8,449,397 and 8,562,441 (the server runs the same script beside the
  player's game and compares the two), US 12,288,212 and 12,437,298 (Supercell: the server carries out the player's command on its own
  copy to allow or refuse a transaction), US 7,517,282 (Microsoft: cheats found by how fast they gain things), US 9,675,874 (what was
  pressed is played again and the ends are compared), US 8,302,199 (Valve: looks into the player's computer); also US 7,801,952,
  11,395,972, 12,343,631, 12,246,249, 10,850,199 and 7,311,608.
  **What we build stays away from those on purpose:** the host doesn't carry out a guest's commands again, keeps no second copy to
  compare with, doesn't judge by how fast somebody gets rich, and never looks into anybody's computer. It counts what came in and what
  went out, and asks one question: can this bag have been made of that?

## A. Friends in the Emberdeep and Skyreach

**Built on 2026-12-30** on claude/multiplayer (godot/net/crossing.gd, godot/world/dimensions.gd). PROTOCOL is 2.

- **Everybody goes together.** Whoever stands in the portal calls the others: "Mike is at the portal to the Emberdeep. It takes you
  all, once everybody is there. Still missing: Joe." It opens when all of you are within 6 blocks, on your feet, with nothing open.
  (The plan had a "yes" from afar; walking there is simpler, and nobody is pulled out of what they're doing.)
- A guest can light the portal and call the Cinder Tyrant. The host does it, by what the guest holds.
- You arrive side by side. Each guest makes the land from the seed and gets what was changed.
- Both bosses go for whoever is near. Their shots are seen by everybody, and a blast gets all who stand in it.
- Who falls there gets up where you all came in, while friends are there.
- Somebody can join, or come back, while you're over there, and comes in beside the host.

**Not in it:** one friend in the Emberdeep while another stays home. The host would have to run two dimensions at once.

**Checked by script:** two and four games go there, build, fight, die, come back, leave and join again, with the same land on every
side. The liar (tests/test_zz_liar.gd, _a_journey) tries it with empty hands, from afar and before it has arrived.
**Not checked:** real computers, a real network, people. A guest's game sometimes says "ObjectDB instances leaked" as it closes;
a handful of things, nothing in play, cause not found.

## B. The host counts

**Built on 2026-12-30** on claude/multiplayer (godot/net/tally.gd, godot/net/watch.gd). PROTOCOL is 3: everybody needs the same build.

**What it is for:** a changed game can say anything. Before this the host believed it. Now a guest who says "I have 64 diamonds"
is asked where from. An honest player notices nothing.

**The count (tally.gd), one for each guest.** What the host saw come in is added: blocks broken, things picked up, what was in a chest,
a trade, a gift, a fish, a reward. What went out is taken off: blocks put down, things thrown, arrows, ammunition. A few times a
minute a guest's game says what is in the bag. The host asks whether it can be made of what is counted, by crafting, smelting (with
the time that takes) or milling, however many steps. What can't is taken out of the bag again, and the host reads whose it was.
Tools count by the uses they have left, too.

**The watch (watch.gd).** Everything is measured at its kindest: the best tool they own, the luckiest hit, time for a slow line.
- Digging no faster than their best tool can; blows no harder and no more often than their best weapon can; a gun needs its rounds.
- Through a wall, or hanging in the air for more than two seconds: back to where they last stood.
- Whoever takes far more than anybody can stand and goes on is sent away.

**When two of you are quicker than the line:** you both break the same block, and only one of you can. Nobody loses by it: both have
what came out, and what couldn't be put down comes back.

**What it doesn't stop:** somebody who is always lucky with what drops by chance; claiming each of the Journal's rewards once without
having done it; seeing more than they should (the land is on their computer). In a creative world nothing is counted.

**How it is checked**
- The liar (tests/test_zz_liar.gd) tries 23 kinds of tricks, eight of them new.
- Two games play every part of the script, with nobody accused of anything.
- Free survival play by script, two games each time, four or five minutes: two rounds on a clean line, one on a poor one (120 to
  180 ms each way, 3 of 100 packets lost) and one on a terrible one (200 to 350 ms, 5 lost). Nobody was accused of anything.
- On lines still worse than that it spoke up twice, and both times it was right: the script had used something before it had arrived.
- Not checked yet: real computers, real people, a long evening. The test build's guide asks for it (point 8).

**If it ever wrongs somebody,** STRICT in godot/net/host.gd turns it back to only writing down what it would have done.

## The order

A and B are done. Codes to join by, or a server that stays up, aren't planned yet; they need the player's word first.

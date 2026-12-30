# Multiplayer, what comes next (plan, not built)

Written by Alex on 2026-12-30, from the code of claude/multiplayer 8bf2d8c. Two big pieces of work. The player picks the order.

**Looked for patents and look-alikes:** not looked yet for these two. To be done before building.

## A. Friends in the Emberdeep and Skyreach

**Today:** their portals stay shut while a friend is with you, and nobody can join while the host is over there.
**Why:** the game keeps one dimension open at a time. Going through a portal puts one away and opens the other
(godot/world/dimensions.gd, travel).

**The plan: everybody goes together.**
1. Whoever steps into the portal starts it, and the others see who is waiting: "Mike is at the portal. Join them?"
2. When everybody stands in it or has said yes, all of you go, and arrive side by side.
3. The host opens the new dimension; each guest makes its land from the seed, as they do for the Overworld, and gets what was changed.
4. Creatures, things lying about, chests and the two bosses there work as they do in the Overworld. The boss's bar shows for everybody.
5. Who dies there gets up in the same dimension while friends are still in it, at the portal, not alone in the Overworld.
6. Joining while the host is over there works too: you arrive beside them.

**Not in it:** one friend in the Emberdeep while another stays home. The host would have to run two dimensions at once: twice the
work for the host's computer, and most of the game is written for one.

**How we know it works:** two and four games by script go there, build, fight, die, come back, and have the same land at the end;
somebody whose line breaks on the way finds their things again.

## B. The host keeps the bags

**Today:** each guest's game keeps its own bag, hearts and blows, and the host takes its word. A changed game can give itself things.
**When it matters:** when strangers can join. Among friends it changes nothing you'd see.

**The plan: an account book, not a slower game.** The guest's game goes on doing everything at once, as now. With each thing it does,
it says why, and the host writes it into a book of what that guest owns. The host works out the result with the same rules itself.
What nobody can explain is taken back.

1. **What comes in** (about fifteen places in the code): blocks broken, things picked up, chests and furnaces, crafting, trading,
   fishing, milking and shearing, the Journal's rewards, spent cases and shells. The host checks each: was that block there, does the
   recipe exist, had they the planks for it, is there water?
2. **What goes out** (about twenty-five): blocks put down, food, bait, shots, wear on tools, what's thrown away.
3. **Blows:** no harder and no faster than the best thing they own can do.
4. **Hearts and walls:** the host counts the damage it dealt and the food it saw eaten, and doesn't let anybody through a wall.
5. The liar in tests/test_zz_liar.gd learns each new trick first; then it's mended.

**The danger in it:** an honest friend must never lose anything because of a slow line. So for a while the book only takes notes
of what it can't explain and takes nothing away; only when long rounds by script end without a single note does it start to.

## The order

**Alex's advice: A first.** Friends notice it the first evening, and two bosses and two dimensions are shut to them today. B protects
against strangers, and strangers can't join before there are codes or a server that stays up, which isn't planned yet.
John put B first. Either way one is finished, tested and pushed before the other begins. Both change what is sent, so everybody
needs the same build (PROTOCOL goes up).

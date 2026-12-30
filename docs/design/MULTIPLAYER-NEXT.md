# Multiplayer, what comes next (A is built, B is a plan)

Written by Alex on 2026-12-30, from the code of claude/multiplayer 8bf2d8c. Two big pieces of work. The player said yes to A first.

**Looked for patents and look-alikes:** for A on 2026-12-30, by web search only, not by a lawyer.
Nothing found that describes a group that has to gather at a portal and goes through together. Nearest: US 8,869,044 (Disney,
moving a player to another player's place across worlds and servers; read about at https://www.patentarcade.com/?p=6736), which
isn't what we do. For B: not looked yet, to be done before building.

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

A is done. B is next. It protects against strangers, and strangers can't join before there are codes or a server that stays up,
which isn't planned yet. B changes what is sent too, so everybody needs the same build again.

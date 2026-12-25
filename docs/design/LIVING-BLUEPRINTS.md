# Living blueprints (Dec 25, Alex)

From the player's own list (NEXT-UPDATE.md, section 5). You design a house once, by building it; the builder of a village
builds it again, block by block, and somebody moves in. Good designs are how villages grow.

## How it plays
1. **Surveyor's Quill** (a storm plume or a string-bound stick, dye and leather). In your hand:
   - *use* on one corner of something you built, then on the opposite corner. The box reaches up by itself to the top of
     what stands there, and takes the floor with it. Name it: it's a blueprint, with a picture.
   - crouch and *use* (or *use* on the sky): your blueprints. Pick one and **set it out**: a ghost of it follows where you
     look, *reload* turns it, *use* pegs it down, *attack* puts it away.
2. **Pegged out**, four stakes and a string show where it goes. In a village that has grown up (Village) and has a builder,
   the builder comes in the morning. Anywhere else it's a guide for your own hands: with the quill held you see what's
   missing.
3. **A chest beside it** (up to 3 blocks off) feeds the work. The builder levels the ground, then lays one layer after the
   other, about a block a second by daylight, up a scaffold that grows with the house; doors, lights and beds last.
4. **Something missing**: the builder waits, with a bubble over their head showing what. Everybody can lend a hand: what you
   place yourself counts.
5. **Done**: the scaffold comes down, and if it's a home it stands free for somebody (world/towns.gd).

## Rules
- 16 x 16 x 16 at first; 32 when a village is a Town (built, see TOWNS.md).
- A blueprint holds blocks you can have: grass, paths and fields become dirt; plants, ivy, water, chests' contents and
  things that can't be broken stay out. Doors are closed, a burning furnace is cold.
- Below the ground outside, natural earth isn't part of it (nobody has to bring a hill), and it's pegged out as deep as it
  stood.
- It can't be pegged where something somebody built is in the way (shown red). Earth, plants and trees in the box are cleared
  into the chest.
- One site at a time for each village, four in a world.
- When you're away, nothing is built where the world isn't loaded; when you come back the hours of daylight that went by
  are made up, as far as the chest goes.
- Creative: it goes up by itself.
- Blueprints are files of yours (`user://blueprints`), in every world, and can be given away. A file from somebody else is
  data only and checked when read.

## Made of
`world/blueprint.gd` (capture, turn, count, order, files), `world/works.gd` (sites, the builder's work, the save),
`world/ghost.gd` (ghost, stakes, scaffold, picture), `player/surveyor.gd` (the quill in your hand),
`ui/blueprint_screen.gd` (naming, the book), a hook in `entities/villager.gd`. For multiplayer: sites belong to the world,
blueprints to a player, and only the world places blocks.

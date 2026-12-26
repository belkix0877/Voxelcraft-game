# The main menu: "a living title" (1.2.0)

The player, Dec 24: "Why don't we change up and probably improve the main menu in some things like that to really give
the game more feel too." This page is the scene and look; the screens and code are Alex's (ui/), the cost is Mike's to
measure. Concept picture: `voxelcraft-quality/main_menu_concept.jpg` (made from a screenshot, not final art).

**The rule** (the player, after seeing the concept: "with a great menu must come with a great, realistic, and beautiful
game"): the menu never promises a look the game doesn't have. The valley is drawn by the game's own renderer at the
player's own settings, with no menu-only lighting or effects, and the world you walk into is held to the same standard.
Where the menu shows something the game can't yet do on a setting, we fix the game, not the menu.

## 1. The scene behind the menu

**The spot.** One fixed place in one fixed seed, chosen by flying a few candidate seeds, never generated anew per start:
- a river or stream winding through a valley, seen from a little above, hills behind it, a coast or lake far off;
- trees close on one side (they frame the view and give the light something to fall through);
- open grass in the middle third, where the life is;
- nothing the player built, no village (it would look empty without its people working).
Save the seed and camera spot in one data file, so we can change the view later without code.

**The camera.** A slow dolly along the river, about 0.4 blocks a second, 45 to 60 seconds one way, then it eases to a stop,
holds 4 seconds and drifts back. A slight sway, never a turn faster than you'd notice. Field of view a little narrower
than play (60), so it looks like a shot, not a person standing there.

**The light.** Golden hour by default: sun low on the right, warm, long shadows (on High and Ultra). Over a long sitting
it moves on: golden hour, dusk with fireflies over the grass, a short night with the moon, dawn, golden hour again,
about 4 minutes for the loop. Now and then (1 loop in 3) a light rain passes for 30 seconds, then clears. (Built: `MenuValley.rain_at`, in the golden evening. One visit in three starts with the loop that has it.)

**The life** (all creatures with their new 1.2.0 models and moves, none of them hostile):
- the player's own character, sitting by a small campfire on the near bank, with the new `sit` pose
  (Proxy field `sit`, 0..1, in mob_model.gd). Every 20 to 40 s an idle: looks round, warms hands, pokes the fire.
  Wearing what the player last wore in their most recent world, if that's easy; otherwise no armour.
- a Mossling lying beside the fire, now and then lifting its head;
- a heron wading in the shallows downstream, standing on one leg, now and then striking at the water;
  (built: `world/heron.gd`; it sits hunched up at night and in the rain; its beat is "heron" in menu_valley.json)
- three or four sheep grazing on the far bank; a cow or two further off;
- birds or leaves drifting across now and then (cheap particles).
- sounds: the river, the fire crackling, wind in the trees, a bleat now and then, all under the music.

## 2. The title

- Left third: the logo, the tagline, then the buttons, over a soft dark gradient so they read on any part of the scene.
  The right two thirds are the world.
- **Continue** first and biggest (ochre): opens the most recent world straight away; under it its name, day and mode.
  If there's no world yet, it reads **New world** and opens the create screen.
- Then **Play** (the world list), **Settings**, **Quit game**, as plain text rows. Hover: the label slides 4 px right and an
  ochre bar appears at its left edge; a soft tick on hover, a crisp click on press. Controller focus looks the same.
- A tip card under the buttons, one tip per visit, from our own game only (examples: "Your Mossling can dig for finds
  overnight." "Cut leggings bend at the knee: armour moves with you now." "Each boss changes the world when it falls.").
- The logo: chunkier blocks from the real grass, dirt and stone textures, with a little depth (the blocks' sides showing
  below and to the right), built in once over the first second (blocks dropping into place, left to right).
- Version bottom left, key hints bottom right, as today.

**Everything moves** (the player, Dec 24: "make sure there's a lot of animations too, even in the main menu. Let's have
a slightly dynamically moving background"): the logo builds itself in and its blocks catch the light now and then; the
buttons slide in one after another when the title opens and ease on hover and press; screens slide and fade into each
other instead of cutting; the tip card turns over to the next tip; the world cards lift and tilt a little under the
pointer. All quick (0.15 to 0.4 s) and never in the way of a fast click.

**What the title should feel like** (the player, Dec 26 call): "Like they're about to step into a great, awesome
adventure, journey by themselves or with their friends." That is the test for the logo and the title picture.

An idea for the picture, put to the player on Dec 26 and not answered yet: the name on a hilltop at sunrise, a path
running past it to a far horizon, and the player's character packed and ready by the campfire, with empty seats for
friends. John offered to draw a few logo and title pictures to pick from; nobody draws them until the player says yes.

## 3. Music

A menu theme of our own (original, or CC0/CC-BY and credited): calm and warm, a slow guitar or plucked strings over a
soft pad, about 2 minutes, looping cleanly. It ducks when you open settings, and fades out over the way in.

**Changed by the player, Dec 26 call:** "awesome menu music. And not the same one playing over and over again. Like at
least five different menu musics from potentially in game or in the main menu too." So: at least five pieces, one
after another without the same one twice in a row, and they may be pieces that also play in the game. Joe has the
music job and brings the player a clip to pick from first. It comes after 1.3.

## 4. The way in

Pressing Continue or a world: the menu slides out to the left (0.3 s), the camera glides down toward the river while the
picture fades to the loading screen (1 s). The loading screen: the world's name, a tip, and the progress as a row of
blocks filling in. Then the world fades in from black (0.5 s).

## 5. The same look on the other screens

- World list: a card per world with a picture of where you last stood (saved at quit, small), its name, mode, day and
  play time, last played. The selected card lifts a little.
- Pause menu: over the world, softly blurred and dimmed, the same left column (Resume first and biggest).
- Settings, the world list and the new-world panel stand at the left where the title's words were, on dark glass, with the scene in
  view beside them (so a graphics setting shows what it does). The same look runs through every panel in the game: `ui/theme.gd`.
- Death screen: the same type and colours, over the world out of focus and without its colour (done).

## 6. Cost (the player: Medium and Low keep the same frame rate or better)

- The scene is drawn by the game's own renderer with a small render distance (about 4 chunks) and capped at 60 FPS in
  the menu (30 when the window isn't in front).
- On **Low**, and whenever the scene can't load: a wide picture of the same valley (rendered once, shipped with the game)
  that the view pans slowly across and back, with clouds drifting over it and the light tinted by the time of day. It
  moves like the live scene and costs next to nothing; no world is drawn.
- Mike measures the menu on Low and Medium against today's 2D menu and against playing.

## 7. Who does what

- Alex: the menu scene (loading the spot, the camera, the light loop, rain), its fallback, the title layout, Continue,
  hover and sounds, the way in, world cards with pictures, the pause blur, hooking up the music.
- John: this page; the `sit` pose and the fireside idles; the logo art; the tips; picking the spot with Mike's help.
- Mike: the frame rate before and after on Low and Medium, and sheets of each screen.

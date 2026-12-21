# Character, creatures, guns and UI (plan)

Written by John on 2026-12-21 for the player's ask: "more GUI or UI features like a player model or better more
realistic character and mob models too and less glitching of the model of the guns too". Everything keeps the
game's own blocky, hand-painted look: "more realistic" here means better proportions, more parts that move, better
animation and better light on them, not photo textures.

## 1. Guns: what's already fixed, what to check next

Already fixed by Mike from the player's 1.0.9 screenshots, merged, and in the coming 1.0.10 test build:
- the doubled "ghost gun" when aiming and reloading, and the gun showing inside the scope view;
- the pistol scope (now a red-dot sight with no black vignette);
- the floating yellow and white squares (casings and smoke now come out of the gun);
- the reload pose swinging off-screen.

Suspects to check next (Mike captures each on Windows and the Mac path before anyone fixes it):
1. The held gun poking into walls and blocks when you stand close to them. Usual fix: draw the held gun and arm in
   their own pass so the world can't cut into them.
2. Small jitter on the held gun at high frame rates (the gun following the camera on a different clock). Fix: move
   it with the same smoothing as the camera.
3. The held gun lit differently from the world in caves, at dusk and by torches. Fix: light it from the same sky
   and block light the terrain uses where you stand.
4. In third person, the gun not sitting in the hand on every gun and pose.

## 2. Your character

- A live 3D you on the inventory screen: wearing your armour, holding what's in your hand, breathing and looking
  around, turnable with the mouse. Built from the same model the game already uses for third person.
- A better player model (v2): elbows and knees that bend, a jacket layer over the body, hair, and more frames in
  the walk, swing, aim and idle animations. Same pixel density as the blocks, so it sits in the world naturally.
- Later: a simple look screen (skin tone, hair, outfit colours), all original art.

## 3. Creatures (mobs)

The same v2 rig for the creatures: zombies with torn cloth layers, skeletons with ribs you can see through, spiders
with jointed legs, and wind-up, flinch and fall animations that make every attack readable. Each creature is done
one at a time and checked in Mike's screenshot walk next to the old one; the old model stays until the new one is
clearly better.

## 4. More UI

- Item tooltips with numbers (damage, armour, durability, what a gun's attachments do).
- An equipment panel beside the 3D you: total armour, damage of what you hold, active effects (Second Wind ready).
- The death screen says when an echo has your things and where it waits.
- Map pins you can place and name.

## Who and when

Alex owns ui/, so the UI pieces are his or go through him. I paint the models (the character painters and
tools/export_characters.js) and write the gun fixes on a side branch; Mike captures before and after. All of it
runs beside the boss chain, after the 1.0.10 test build, smallest and most visible first: gun fixes, the 3D you,
tooltips, then the v2 models.

# High and Ultra: a better-looking, glitch-free, faster picture (plan)

Written by John on 2026-12-21 for the player's ask: "better more realistic and faster or more visual glitching free /
optimized shaders in the high to ultra graphic settings". Low and Medium stay exactly as they are. Nothing here
touches the voxel look (crisp blocks stay crisp): the work is light, shadow, water, sky and air.

## What High and Ultra do today (from the code, 2026-12-21)

- Shadows: 4-split sun shadows, atlas 4096 (High) / 8192 (Ultra), shadow_blur 1.5, soft filter by setting. The
  engine's default bias and normal bias; no split blending (`directional_shadow_blend_splits` off).
- SSAO on with the engine's default radius and intensity; glow on (intensity 0.4, bloom 0.05, default threshold).
- Filmic tonemap at exposure 1.0; depth fog with sun scatter at dusk; far terrain to +384 blocks.
- Water: "Mirror" mode adds screen-space reflections (32 steps + 5 refine), Forward+ only.
- Terrain lighting is our own (sky light, block light, sun gated by sky exposure), matched between Forward+ and the
  Mac's OpenGL path. That matching is fragile, so every change below is checked on both.

## Glitches to confirm first (suspects from reading the code; Mike captures each one before anyone fixes it)

1. Shadow cascade seams: with split blending off, the line where one cascade hands over to the next can pop as you
   walk or turn. Fix: blend splits, and fade the last split out instead of cutting it.
2. Shadow acne and floating shadows on block faces: default bias isn't tuned for 1 m cubes. Fix: tune bias and
   normal bias per split for our block scale and test at noon, dusk and on the 45-degree sun.
3. Shadow shimmer when the camera moves slowly (texel crawl on block edges). Fix: confirm shadow stabilisation and
   snap the cascades to texel steps.
4. SSAO halos around leaves and the player's hand, and SSAO doubling with our baked block AO (corners too dark).
   Fix: smaller radius, lower intensity, and fade it with distance so it adds contact shading only.
5. Glow bleeding from bright sky and snow at noon (not just torches and lava). Fix: raise the HDR threshold so
   only real light sources bloom.
6. Mirror water: smears at the screen edges and "ghost" reflections of things in front of the water. Fix: fade
   reflections near screen edges and reject hits that are in front of the surface.
7. Far terrain fade band: a dithered ring where real chunks meet far tiles, most visible at dusk. Fix: fade over
   more distance and match the fog colour at the seam.

## What to add (each one off on Low/Medium, measured before and after on the same seeds)

| Piece | High | Ultra | Why it looks more real | Cost |
|---|---|---|---|---|
| Tuned shadows (1-3 above) | yes | yes | clean, stable contact shadows | free or cheaper |
| Soft sun shadows that sharpen near the caster | - | yes | trees cast crisp trunks and soft crowns | small |
| Light shafts through leaves and cave mouths (volumetric fog, thin) | - | yes, Forward+ only | morning beams, dusty caves | moderate, capped |
| Bounce light (SSIL) | - | yes, Forward+ only | lit floors tint walls, caves glow from lava | moderate |
| Water: depth colour (deeper is darker and bluer), shoreline foam, refraction that never bleeds foreground | yes | yes | lakes read as deep, shores as wet | small |
| Wet blocks shine in rain (a little specular on tops) | yes | yes | rain changes the world, not just the sky | small |
| Sky: sun and moon halo by air thickness, warmer dusk scattering | yes | yes | horizons stop looking flat | tiny |
| Tonemap and colour grade pass (one curve both renderers share) | yes | yes | richer colours without crushed nights | free |

"Faster" comes from the tuning items (fewer wasted shadow texels, half-resolution SSAO and SSIL, capped fog),
so High should end up as fast or faster than today, and Ultra spends the savings on the new effects.

## How we check it

- Mike's screenshot walk at fixed seeds and times (noon, dusk, night, rain, underwater, a cave with lava, a forest)
  on Windows (DirectX 12 and Vulkan) and the Mac's OpenGL path, before and after each piece, side by side.
- Frame time on the same walk at High and Ultra; any piece that costs more than it shows gets cut or moved to Ultra.
- New tests where they can see it: shader compile on both renderers (test_shaders_compile), the brightness match
  between renderers (test_sun_pass, test_low_sun), and the existing water and texture tests.

## Order

After the 1.0.10 playtest build and the echo and progression tests. It runs beside the boss chain, not instead of
it: I design and write the shader changes on a side branch, Mike captures, Alex reviews and merges.

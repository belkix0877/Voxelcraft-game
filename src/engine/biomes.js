// Biome definitions. A biome is chosen from temperature + humidity noise and
// controls surface blocks, tree density, height modifiers and decorations.
import { byName } from "./blocks.js";

export const BIOMES = {
  PLAINS: {
    name: "Plains",
    surface: byName("Grass Block"),
    subsurface: byName("Dirt"),
    treeDensity: 0.012,
    grassColor: 0x7cbd56,
    fogColor: 0x9fc4ff,
    heightScale: 1.0,
    baseHeight: 4,
  },
  FOREST: {
    name: "Forest",
    surface: byName("Grass Block"),
    subsurface: byName("Dirt"),
    treeDensity: 0.06,
    grassColor: 0x5fa83f,
    fogColor: 0x9fc4ff,
    heightScale: 1.1,
    baseHeight: 5,
  },
  DESERT: {
    name: "Desert",
    surface: byName("Sand"),
    subsurface: byName("Sandstone"),
    treeDensity: 0.0,
    cactusDensity: 0.02,
    grassColor: 0xd9cf8e,
    fogColor: 0xe8dca0,
    heightScale: 0.7,
    baseHeight: 3,
  },
  MOUNTAINS: {
    name: "Mountains",
    surface: byName("Grass Block"),
    subsurface: byName("Dirt"),
    treeDensity: 0.01,
    grassColor: 0x86a35a,
    fogColor: 0xbcd0e8,
    heightScale: 2.6,
    baseHeight: 8,
    stoneAbove: 22,
    snowAbove: 30,
  },
  SNOWY: {
    name: "Snowy Tundra",
    surface: byName("Snow"),
    subsurface: byName("Dirt"),
    treeDensity: 0.02,
    grassColor: 0xd9e8ec,
    fogColor: 0xdfeaf2,
    heightScale: 1.0,
    baseHeight: 4,
  },
  OCEAN: {
    name: "Ocean",
    surface: byName("Sand"),
    subsurface: byName("Sand"),
    treeDensity: 0,
    grassColor: 0x4a78c2,
    fogColor: 0x9fc4ff,
    heightScale: 0.5,
    baseHeight: -6,
    ocean: true,
  },
};

const LIST = Object.values(BIOMES);

// Select a biome from temperature [-1,1] and humidity [-1,1] and continentalness.
export function pickBiome(temp, humid, height) {
  if (height < 0.28) return BIOMES.OCEAN;
  if (height > 0.72) return BIOMES.MOUNTAINS;
  if (temp > 0.45 && humid < 0.0) return BIOMES.DESERT;
  if (temp < -0.4) return BIOMES.SNOWY;
  if (humid > 0.25) return BIOMES.FOREST;
  return BIOMES.PLAINS;
}

export { LIST as BIOME_LIST };

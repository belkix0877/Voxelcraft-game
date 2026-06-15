// Item registry. Items are either placeable blocks (id matches a block id) or
// non-block items like tools and materials. Tools have a tier + kind that
// affect mining speed and what blocks can be harvested.
import { BLOCKS, byName, TOOL, MAT } from "./blocks.js";

// Non-block items start above the block id range.
export const ITEMS = {};

let nextId = 1000;
function item(def) {
  const id = nextId++;
  ITEMS[id] = Object.assign({ id }, def);
  ITEMS[def.key] = ITEMS[id];
  return id;
}

// Materials
export const STICK = item({ key: "stick", name: "Stick", icon: "stick" });
export const COAL = item({ key: "coal", name: "Coal", icon: "coal", fuel: 8 });
export const RAW_IRON = item({ key: "raw_iron", name: "Raw Iron", icon: "iron" });
export const IRON_INGOT = item({ key: "iron_ingot", name: "Iron Ingot", icon: "iron_ingot" });
export const GOLD_INGOT = item({ key: "gold_ingot", name: "Gold Ingot", icon: "gold_ingot" });
export const DIAMOND = item({ key: "diamond", name: "Diamond", icon: "diamond" });
export const REDSTONE = item({ key: "redstone", name: "Redstone", icon: "redstone" });
export const EMERALD = item({ key: "emerald", name: "Emerald", icon: "emerald" });
export const APPLE = item({ key: "apple", name: "Apple", icon: "apple", food: 4 });
export const BREAD = item({ key: "bread", name: "Bread", icon: "bread", food: 6 });
export const PORKCHOP = item({ key: "porkchop", name: "Cooked Porkchop", icon: "porkchop", food: 8 });

// Tools: kind = SHOVEL/PICKAXE/AXE/SWORD, tier = WOOD..DIAMOND
function tool(key, name, kind, tier, durability, damage) {
  return item({ key, name, icon: key, tool: true, kind, tier, durability, damage });
}
export const WOOD_SWORD = tool("wood_sword", "Wooden Sword", MAT.SWORD, TOOL.WOOD, 60, 4);
export const WOOD_PICK = tool("wood_pickaxe", "Wooden Pickaxe", MAT.PICKAXE, TOOL.WOOD, 60, 2);
export const WOOD_AXE = tool("wood_axe", "Wooden Axe", MAT.AXE, TOOL.WOOD, 60, 3);
export const WOOD_SHOVEL = tool("wood_shovel", "Wooden Shovel", MAT.SHOVEL, TOOL.WOOD, 60, 2);
export const STONE_SWORD = tool("stone_sword", "Stone Sword", MAT.SWORD, TOOL.STONE, 132, 5);
export const STONE_PICK = tool("stone_pickaxe", "Stone Pickaxe", MAT.PICKAXE, TOOL.STONE, 132, 3);
export const STONE_AXE = tool("stone_axe", "Stone Axe", MAT.AXE, TOOL.STONE, 132, 4);
export const STONE_SHOVEL = tool("stone_shovel", "Stone Shovel", MAT.SHOVEL, TOOL.STONE, 132, 3);
export const IRON_SWORD = tool("iron_sword", "Iron Sword", MAT.SWORD, TOOL.IRON, 250, 6);
export const IRON_PICK = tool("iron_pickaxe", "Iron Pickaxe", MAT.PICKAXE, TOOL.IRON, 250, 4);
export const IRON_AXE = tool("iron_axe", "Iron Axe", MAT.AXE, TOOL.IRON, 250, 5);
export const IRON_SHOVEL = tool("iron_shovel", "Iron Shovel", MAT.SHOVEL, TOOL.IRON, 250, 4);
export const DIAMOND_SWORD = tool("diamond_sword", "Diamond Sword", MAT.SWORD, TOOL.DIAMOND, 1561, 7);
export const DIAMOND_PICK = tool("diamond_pickaxe", "Diamond Pickaxe", MAT.PICKAXE, TOOL.DIAMOND, 1561, 5);
export const DIAMOND_AXE = tool("diamond_axe", "Diamond Axe", MAT.AXE, TOOL.DIAMOND, 1561, 6);
export const DIAMOND_SHOVEL = tool("diamond_shovel", "Diamond Shovel", MAT.SHOVEL, TOOL.DIAMOND, 1561, 5);

// Is the given numeric id a block (placeable)?
export function isBlock(id) {
  return id > 0 && id < 1000 && BLOCKS[id];
}

export function itemName(id) {
  if (isBlock(id)) return BLOCKS[id].name;
  return ITEMS[id] ? ITEMS[id].name : "Unknown";
}

export function itemDef(id) {
  if (isBlock(id)) return BLOCKS[id];
  return ITEMS[id];
}

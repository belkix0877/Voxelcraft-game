// Deeper gameplay test: drives real game code paths (mining loop, drops,
// furnace smelting, 3x3 crafting, explosions, gravity, mob combat,
// import/export) to surface logic bugs.
const http = require("http");
const fs = require("fs");
const path = require("path");
const puppeteer = require("puppeteer");

const ROOT = path.join(__dirname, "..");
const PORT = 8098;
const MIME = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".png": "image/png", ".wav": "audio/wav", ".json": "application/json" };

function startServer() {
  return new Promise((resolve) => {
    const s = http.createServer((req, res) => {
      let p = decodeURIComponent(req.url.split("?")[0]);
      if (p === "/") p = "/index.html";
      fs.readFile(path.join(ROOT, p), (err, data) => {
        if (err) { res.writeHead(404); res.end("404"); return; }
        res.writeHead(200, { "Content-Type": MIME[path.extname(p)] || "application/octet-stream" });
        res.end(data);
      });
    });
    s.listen(PORT, () => resolve(s));
  });
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const server = await startServer();
  const errors = [];
  const browser = await puppeteer.launch({
    headless: "new",
    args: ["--no-sandbox", "--enable-unsafe-swiftshader", "--use-gl=angle", "--use-angle=swiftshader", "--mute-audio"],
  });
  const page = await browser.newPage();
  page.on("pageerror", (e) => errors.push("pageerror: " + e.message));
  page.on("console", (m) => { if (m.type() === "error" && !m.text().includes("favicon")) errors.push("console.error: " + m.text()); });

  const check = (name, cond, detail) => {
    console.log((cond ? "✓ " : "✗ ") + name + (detail ? ": " + detail : ""));
    if (!cond) errors.push(name + " failed" + (detail ? " (" + detail + ")" : ""));
  };

  try {
    await page.goto(`http://localhost:${PORT}/index.html`, { waitUntil: "networkidle2" });
    await page.waitForFunction("window.__game !== undefined", { timeout: 20000 });
    await page.evaluate(() => window.__game.newWorld("gameplay", "creative"));
    await sleep(1500);

    // 1. mining a block via real break path drops item in survival
    const mine = await page.evaluate(() => {
      const g = window.__game;
      g.player.gameMode = "survival";
      g.inventory.slots = new Array(36).fill(null);
      // give a wooden pickaxe so stone is harvestable (item consts are numeric ids)
      g.inventory.slots[0] = { id: g.__items.WOOD_PICK, count: 1 };
      g.inventory.selected = 0;
      g.world.setBlock(5, 60, 5, 3); // stone
      const before = g.world.getBlock(5, 60, 5);
      g._breakBlock([5, 60, 5], g.__BLOCKS[3]);
      const after = g.world.getBlock(5, 60, 5);
      const cobbleId = g.__byName("Cobblestone");
      return { before, after, cobble: g.inventory.count(cobbleId) };
    });
    check("Mining stone drops cobblestone", mine.after === 0 && mine.cobble === 1, JSON.stringify(mine));

    // 2. 3x3 crafting: cobblestone -> furnace
    const craft3 = await page.evaluate(() => {
      const g = window.__game;
      const cobble = g.__byName("Cobblestone");
      const grid = [cobble, cobble, cobble, cobble, 0, cobble, cobble, cobble, cobble];
      const rec = g.__matchRecipe(grid, 3, true);
      const furnace = g.__byName("Furnace");
      return { ok: !!rec, isFurnace: rec && rec.out === furnace };
    });
    check("3x3 crafting cobble->furnace", craft3.ok && craft3.isFurnace, JSON.stringify(craft3));

    // 3. furnace smelting: iron ore + coal -> iron ingot
    const smelt = await page.evaluate(async () => {
      const g = window.__game;
      const ironOre = g.__byName("Iron Ore");
      const f = g._newFurnace();
      f.input = { id: ironOre, count: 1 };
      f.fuel = { id: g.__items.COAL, count: 1 };
      g.furnaces["1,1,1"] = f;
      // tick enough to smelt (cookMax=10s); run 11s of sim
      for (let i = 0; i < 120; i++) g._updateFurnaces(0.1);
      return { output: f.output, fuelUsed: f.fuel === null || f.fuel.count < 1 };
    });
    const ironIngotId = await page.evaluate(() => window.__game.__items.IRON_INGOT);
    check("Furnace smelts iron ore -> ingot", smelt.output && smelt.output.id === ironIngotId, JSON.stringify(smelt.output));

    // 4. explosion clears blocks
    const boom = await page.evaluate(() => {
      const g = window.__game;
      // fill a small region with dirt
      for (let x = 0; x < 3; x++) for (let y = 50; y < 53; y++) for (let z = 0; z < 3; z++) g.world.setBlock(20 + x, y, 20 + z, 2);
      g._explode(21, 51, 21, 3);
      let remaining = 0;
      for (let x = 0; x < 3; x++) for (let y = 50; y < 53; y++) for (let z = 0; z < 3; z++) if (g.world.getBlock(20 + x, y, 20 + z) !== 0) remaining++;
      return remaining;
    });
    check("Explosion clears blocks", boom === 0, "remaining=" + boom);

    // 5. gravity: floating sand falls
    const grav = await page.evaluate(() => {
      const g = window.__game;
      const sand = g.__byName("Sand");
      // clear column then place floating sand
      for (let y = 55; y < 65; y++) g.world.setBlock(30, y, 30, 0);
      g.world.setBlock(30, 54, 30, 3); // stone floor
      g.world.setBlock(30, 62, 30, sand); // floating
      g._applyGravity(30, 62, 30);
      // find where sand ended
      let sy = -1;
      for (let y = 55; y < 65; y++) if (g.world.getBlock(30, y, 30) === sand) sy = y;
      return sy;
    });
    check("Gravity drops floating sand to floor", grav === 55, "landedY=" + grav);

    // 6. mob combat kills mob
    const combat = await page.evaluate(() => {
      const g = window.__game;
      const Mob = g.mobs.mobs[0] ? g.mobs.mobs[0].constructor : null;
      // spawn a mob right in front and damage it
      g.mobs._trySpawn(g.player, false);
      let killed = false;
      if (g.mobs.mobs.length) {
        const m = g.mobs.mobs[g.mobs.mobs.length - 1];
        for (let i = 0; i < 30; i++) m.hurt(5, null);
        killed = m.dead;
      }
      return { mobCount: g.mobs.mobs.length, killed };
    });
    check("Mob takes damage and dies", combat.killed, JSON.stringify(combat));

    // 7. export/import roundtrip preserves edits
    const roundtrip = await page.evaluate(async () => {
      const g = window.__game;
      g.world.setBlock(7, 71, 7, 12); // glass marker
      g.worldName = "rt";
      const worldData = g.world.serialize();
      worldData.furnaces = g.furnaces;
      const snap = g.saver.snapshot("rt", g.world, g.player, g.inventory);
      snap.world = worldData;
      // simulate file roundtrip via JSON string -> migrate
      const text = JSON.stringify(snap);
      const parsed = g.saver.migrate(JSON.parse(text));
      return { hasGlass: parsed.world.edits["7,71,7"] === 12, version: parsed.version, name: parsed.name };
    });
    check("Export/import roundtrip preserves edits", roundtrip.hasGlass, JSON.stringify(roundtrip));

    // 8. biomes vary across the map
    const biomes = await page.evaluate(() => {
      const g = window.__game;
      const set = new Set();
      for (let i = 0; i < 60; i++) {
        const b = g.world.biomeAt(i * 200, i * 137).biome.name;
        set.add(b);
      }
      return [...set];
    });
    check("Multiple biomes generate", biomes.length >= 3, biomes.join(", "));

    // 9. tool durability decrements
    const dura = await page.evaluate(() => {
      const g = window.__game;
      g.player.gameMode = "survival";
      const pick = g.__items.IRON_PICK; // numeric id
      g.inventory.slots = new Array(36).fill(null);
      g.inventory.slots[0] = { id: pick, count: 1 };
      g.inventory.selected = 0;
      g.world.setBlock(40, 60, 40, 3); // stone
      g._breakBlock([40, 60, 40], g.__BLOCKS[3]);
      const slot = g.inventory.slots[0];
      return slot ? slot.dur : null;
    });
    check("Tool durability decrements", dura !== null && dura < 250, "dur=" + dura);

  } catch (e) {
    errors.push("EXCEPTION: " + e.message + "\n" + e.stack);
  }

  await browser.close();
  server.close();
  console.log("\n===== RESULT =====");
  if (errors.length === 0) { console.log("✅ ALL GAMEPLAY CHECKS PASSED"); process.exit(0); }
  else { console.log("❌ " + errors.length + " ERROR(S):"); errors.forEach((e) => console.log("  - " + e)); process.exit(1); }
})();

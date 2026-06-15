// Headless smoke test: boots the game in Chromium, creates a world, and
// exercises core systems (chunk meshing, mining, placing, crafting, save/load,
// mob spawning) while capturing console errors and uncaught exceptions.
const http = require("http");
const fs = require("fs");
const path = require("path");
const puppeteer = require("puppeteer");

const ROOT = path.join(__dirname, "..");
const PORT = 8099;
const MIME = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css",
  ".png": "image/png", ".wav": "audio/wav", ".json": "application/json",
};

function startServer() {
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      let p = decodeURIComponent(req.url.split("?")[0]);
      if (p === "/") p = "/index.html";
      const fp = path.normalize(path.join(ROOT, p));
      fs.readFile(fp, (err, data) => {
        if (err) {
          res.writeHead(404);
          res.end("404");
          return;
        }
        res.writeHead(200, { "Content-Type": MIME[path.extname(fp)] || "application/octet-stream" });
        res.end(data);
      });
    });
    server.listen(PORT, () => resolve(server));
  });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const server = await startServer();
  const errors = [];
  const logs = [];
  const browser = await puppeteer.launch({
    headless: "new",
    args: [
      "--no-sandbox",
      "--enable-unsafe-swiftshader",
      "--use-gl=angle",
      "--use-angle=swiftshader",
      "--enable-webgl",
      "--ignore-gpu-blocklist",
      "--mute-audio",
    ],
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1024, height: 720 });

  page.on("console", (msg) => {
    const t = msg.type();
    logs.push(`[${t}] ${msg.text()}`);
    if (t === "error") errors.push("console.error: " + msg.text());
  });
  page.on("pageerror", (err) => errors.push("pageerror: " + err.message));
  page.on("requestfailed", (req) => {
    // ignore favicon
    if (!req.url().includes("favicon")) errors.push("requestfailed: " + req.url() + " " + req.failure().errorText);
  });

  try {
    await page.goto(`http://localhost:${PORT}/index.html`, { waitUntil: "networkidle2", timeout: 30000 });
    // wait for game object
    await page.waitForFunction("window.__game !== undefined", { timeout: 20000 });
    console.log("✓ Game initialized");

    // create a new survival world with fixed seed
    await page.evaluate(() => window.__game.newWorld("testseed", "survival"));
    await sleep(2500); // let chunks stream in

    const stats = await page.evaluate(() => {
      const g = window.__game;
      return {
        loadedChunks: g.loadedChunks.size,
        sceneChildren: g.scene.children.length,
        playerY: g.player.pos.y,
        atlasTextures: g.atlas ? g.atlas.texture !== null : false,
        soundsLoaded: Object.keys(g.sounds.buffers).length,
      };
    });
    console.log("✓ World created:", JSON.stringify(stats));
    if (stats.loadedChunks < 5) errors.push("Too few chunks loaded: " + stats.loadedChunks);
    if (!stats.atlasTextures) errors.push("Atlas texture not loaded");
    if (stats.soundsLoaded < 10) errors.push("Sounds not loaded: " + stats.soundsLoaded);

    // verify terrain has solid blocks under player
    const terrain = await page.evaluate(() => {
      const g = window.__game;
      const x = Math.floor(g.player.pos.x), z = Math.floor(g.player.pos.z);
      let solid = 0;
      for (let y = 0; y < 80; y++) if (g.world.getBlock(x, y, z) !== 0) solid++;
      return solid;
    });
    console.log("✓ Terrain column solid blocks:", terrain);
    if (terrain < 5) errors.push("Terrain seems empty: " + terrain);

    // test break + place
    const editTest = await page.evaluate(() => {
      const g = window.__game;
      const x = Math.floor(g.player.pos.x), z = Math.floor(g.player.pos.z);
      const top = g.world.columnTop(x, z);
      const before = g.world.getBlock(x, top, z);
      g.world.setBlock(x, top, z, 0); // break
      const afterBreak = g.world.getBlock(x, top, z);
      g.world.setBlock(x, top, z, before); // place back
      const afterPlace = g.world.getBlock(x, top, z);
      return { before, afterBreak, afterPlace };
    });
    console.log("✓ Break/place:", JSON.stringify(editTest));
    if (editTest.afterBreak !== 0 || editTest.afterPlace !== editTest.before) {
      errors.push("Break/place failed: " + JSON.stringify(editTest));
    }

    // test crafting recipe matching (log -> planks)
    const craftTest = await page.evaluate(async () => {
      const cr = await import("./src/engine/crafting.js");
      const bl = await import("./src/engine/blocks.js");
      const log = bl.byName("Oak Log");
      const grid = [log, 0, 0, 0]; // 2x2 shapeless single log
      const rec = cr.matchRecipe(grid, 2, false);
      return rec ? { out: rec.out, count: rec.count } : null;
    });
    console.log("✓ Crafting (log->planks):", JSON.stringify(craftTest));
    if (!craftTest || craftTest.count !== 4) errors.push("Crafting recipe failed");

    // test inventory add/remove
    const invTest = await page.evaluate(() => {
      const g = window.__game;
      const id = 3; // stone
      g.inventory.add(id, 100);
      const c1 = g.inventory.count(id);
      g.inventory.remove(id, 30);
      const c2 = g.inventory.count(id);
      return { c1, c2 };
    });
    console.log("✓ Inventory:", JSON.stringify(invTest));
    if (invTest.c1 !== 100 || invTest.c2 !== 70) errors.push("Inventory math failed");

    // test save + load roundtrip
    const saveTest = await page.evaluate(() => {
      const g = window.__game;
      g.world.setBlock(10, 70, 10, 5); // sand marker
      g.worldName = "test_roundtrip";
      g.saveWorld(true);
      const snap = g.saver.loadLocal("test_roundtrip");
      const hasEdit = snap && snap.world && snap.world.edits["10,70,10"] === 5;
      return { saved: !!snap, hasEdit, seed: snap ? snap.seed : null };
    });
    console.log("✓ Save/load:", JSON.stringify(saveTest));
    if (!saveTest.saved || !saveTest.hasEdit) errors.push("Save/load roundtrip failed");

    // let mobs spawn + run a few seconds of the real loop to catch runtime errors
    await sleep(4000);
    const runtime = await page.evaluate(() => {
      const g = window.__game;
      return { mobs: g.mobs.mobs.length, health: g.player.health, running: g.running, daylight: g.daylight };
    });
    console.log("✓ After runtime:", JSON.stringify(runtime));

    // render a frame to PNG for visual confirmation
    await page.screenshot({ path: path.join(ROOT, "screenshot.png") });
    console.log("✓ Screenshot saved");

  } catch (e) {
    errors.push("TEST EXCEPTION: " + e.message + "\n" + e.stack);
  }

  await browser.close();
  server.close();

  console.log("\n===== RESULT =====");
  if (errors.length === 0) {
    console.log("✅ ALL CHECKS PASSED — no errors detected");
    process.exit(0);
  } else {
    console.log("❌ " + errors.length + " ERROR(S):");
    errors.forEach((e) => console.log("  - " + e));
    console.log("\n--- recent console logs ---");
    logs.slice(-30).forEach((l) => console.log("  " + l));
    process.exit(1);
  }
})();

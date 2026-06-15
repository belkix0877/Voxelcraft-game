// Builds a single texture atlas from the individual block PNGs and provides
// per-tile UV coordinates. Uses NearestFilter + no mipmaps + UV inset to avoid
// texture bleeding between atlas tiles.
import * as THREE from "../../vendor/three.module.js";
import { TEXTURE_NAMES } from "./blocks.js";

const TILE = 16; // source texture size in px
const PAD = 4; // padding px around each tile to avoid bleeding

export class TextureAtlas {
  constructor() {
    this.cols = Math.ceil(Math.sqrt(TEXTURE_NAMES.length));
    this.rows = Math.ceil(TEXTURE_NAMES.length / this.cols);
    this.cellPx = TILE + PAD * 2;
    this.width = this.cols * this.cellPx;
    this.height = this.rows * this.cellPx;
    this.texture = null;
  }

  async load(basePath = "assets/textures/") {
    const canvas = document.createElement("canvas");
    canvas.width = this.width;
    canvas.height = this.height;
    const ctx = canvas.getContext("2d");
    ctx.imageSmoothingEnabled = false;
    ctx.clearRect(0, 0, this.width, this.height);

    await Promise.all(
      TEXTURE_NAMES.map((name, i) => this._drawTile(ctx, basePath + name + ".png", i))
    );

    const tex = new THREE.CanvasTexture(canvas);
    tex.magFilter = THREE.NearestFilter;
    tex.minFilter = THREE.NearestFilter;
    tex.generateMipmaps = false;
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.wrapS = THREE.ClampToEdgeWrapping;
    tex.wrapT = THREE.ClampToEdgeWrapping;
    this.texture = tex;
    return tex;
  }

  _drawTile(ctx, url, index) {
    return new Promise((resolve) => {
      const img = new Image();
      img.onload = () => {
        const cx = (index % this.cols) * this.cellPx;
        const cy = Math.floor(index / this.cols) * this.cellPx;
        // Draw the tile then extend its edges into the padding (clamp) to
        // prevent seams when the GPU samples slightly outside the tile.
        ctx.drawImage(img, 0, 0, TILE, TILE, cx + PAD, cy + PAD, TILE, TILE);
        // top/bottom edge bleed
        ctx.drawImage(img, 0, 0, TILE, 1, cx + PAD, cy, TILE, PAD);
        ctx.drawImage(img, 0, TILE - 1, TILE, 1, cx + PAD, cy + PAD + TILE, TILE, PAD);
        // left/right edge bleed
        ctx.drawImage(img, 0, 0, 1, TILE, cx, cy + PAD, PAD, TILE);
        ctx.drawImage(img, TILE - 1, 0, 1, TILE, cx + PAD + TILE, cy + PAD, PAD, TILE);
        resolve();
      };
      img.onerror = () => {
        // Missing texture: fill magenta so it's obvious, then continue.
        const cx = (index % this.cols) * this.cellPx;
        const cy = Math.floor(index / this.cols) * this.cellPx;
        ctx.fillStyle = "#ff00ff";
        ctx.fillRect(cx + PAD, cy + PAD, TILE, TILE);
        resolve();
      };
      img.src = url;
    });
  }

  // Returns [u0, v0, u1, v1] for a tile index (v is flipped for WebGL).
  uv(index) {
    const col = index % this.cols;
    const row = Math.floor(index / this.cols);
    const inset = 0.5 / this.width; // half-pixel inset
    const u0 = (col * this.cellPx + PAD) / this.width + inset;
    const u1 = (col * this.cellPx + PAD + TILE) / this.width - inset;
    // Flip vertically for WebGL UV space
    const v1 = 1 - (row * this.cellPx + PAD) / this.height - inset;
    const v0 = 1 - (row * this.cellPx + PAD + TILE) / this.height + inset;
    return [u0, v0, u1, v1];
  }
}

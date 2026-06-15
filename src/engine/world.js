// World: chunk storage, procedural terrain generation, block get/set, and
// per-chunk mesh building (opaque + transparent passes) with simple ambient
// occlusion baked into vertex colors.
import * as THREE from "../../vendor/three.module.js";
import { BLOCKS, AIR, byName, faceTexture, isOpaque } from "./blocks.js";
import { Noise, hashFloat } from "./noise.js";
import { pickBiome, BIOMES } from "./biomes.js";

export const CHUNK_SIZE = 16;
export const WORLD_HEIGHT = 128;
export const SEA_LEVEL = 40;

const FACES = [
  // dir, normal, corners (4 verts CCW), used for AO neighbor sampling
  { n: [1, 0, 0], corners: [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1]] },   // +X
  { n: [-1, 0, 0], corners: [[0, 0, 1], [0, 1, 1], [0, 1, 0], [0, 0, 0]] },  // -X
  { n: [0, 1, 0], corners: [[0, 1, 1], [1, 1, 1], [1, 1, 0], [0, 1, 0]] },   // +Y top
  { n: [0, -1, 0], corners: [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]] },  // -Y bottom
  { n: [0, 0, 1], corners: [[1, 0, 1], [1, 1, 1], [0, 1, 1], [0, 0, 1]] },   // +Z
  { n: [0, 0, -1], corners: [[0, 0, 0], [0, 1, 0], [1, 1, 0], [1, 0, 0]] },  // -Z
];

function key(cx, cz) {
  return cx + "," + cz;
}

class Chunk {
  constructor(cx, cz) {
    this.cx = cx;
    this.cz = cz;
    this.data = new Uint8Array(CHUNK_SIZE * WORLD_HEIGHT * CHUNK_SIZE);
    this.generated = false;
    this.dirty = true;
    this.opaqueMesh = null;
    this.transMesh = null;
  }
  idx(x, y, z) {
    return (y * CHUNK_SIZE + z) * CHUNK_SIZE + x;
  }
  get(x, y, z) {
    if (y < 0 || y >= WORLD_HEIGHT) return AIR;
    return this.data[this.idx(x, y, z)];
  }
  set(x, y, z, v) {
    if (y < 0 || y >= WORLD_HEIGHT) return;
    this.data[this.idx(x, y, z)] = v;
  }
}

export class World {
  constructor(seed = 1337) {
    this.seed = seed >>> 0;
    this.chunks = new Map();
    this.edits = {}; // "x,y,z" -> blockId, player modifications (persisted)
    this._initNoise();
    this.GRASS = byName("Grass Block");
    this.DIRT = byName("Dirt");
    this.STONE = byName("Stone");
    this.SAND = byName("Sand");
    this.WATER = byName("Water");
    this.BEDROCK = byName("Bedrock");
    this.LOG = byName("Oak Log");
    this.LEAVES = byName("Oak Leaves");
    this.SNOW = byName("Snow");
    this.CACTUS = byName("Cactus");
    this.SANDSTONE = byName("Sandstone");
  }

  _initNoise() {
    this.heightNoise = new Noise(this.seed);
    this.tempNoise = new Noise(this.seed + 101);
    this.humidNoise = new Noise(this.seed + 202);
    this.contNoise = new Noise(this.seed + 303);
    this.caveNoise = new Noise(this.seed + 404);
    this.oreNoise = new Noise(this.seed + 505);
  }

  setSeed(seed) {
    this.seed = seed >>> 0;
    this._initNoise();
  }

  // ----- biome / height sampling -----
  biomeAt(wx, wz) {
    const t = this.tempNoise.fbm(wx * 0.004, wz * 0.004, 3);
    const h = this.humidNoise.fbm(wx * 0.004, wz * 0.004, 3);
    const c = (this.contNoise.fbm(wx * 0.0016, wz * 0.0016, 2) + 1) / 2;
    return { biome: pickBiome(t, h, c), temp: t, humid: h, cont: c };
  }

  surfaceHeight(wx, wz, biome) {
    const base = this.heightNoise.fbm(wx * 0.012, wz * 0.012, 4);
    const ridge = this.heightNoise.fbm(wx * 0.03, wz * 0.03, 2) * 0.4;
    let h = SEA_LEVEL + biome.baseHeight + (base + ridge) * 12 * biome.heightScale;
    if (biome.ocean) h = SEA_LEVEL - 6 + base * 4;
    return Math.floor(h);
  }

  // ----- chunk access -----
  getChunk(cx, cz, create = true) {
    const k = key(cx, cz);
    let c = this.chunks.get(k);
    if (!c && create) {
      c = new Chunk(cx, cz);
      this.chunks.set(k, c);
      this.generateChunk(c);
    }
    return c;
  }

  hasChunk(cx, cz) {
    return this.chunks.has(key(cx, cz));
  }

  getBlock(x, y, z) {
    if (y < 0 || y >= WORLD_HEIGHT) return AIR;
    const cx = Math.floor(x / CHUNK_SIZE);
    const cz = Math.floor(z / CHUNK_SIZE);
    const c = this.chunks.get(key(cx, cz));
    if (!c) return AIR;
    const lx = x - cx * CHUNK_SIZE;
    const lz = z - cz * CHUNK_SIZE;
    return c.get(lx, y, lz);
  }

  setBlock(x, y, z, v, track = true) {
    if (y < 0 || y >= WORLD_HEIGHT) return;
    const cx = Math.floor(x / CHUNK_SIZE);
    const cz = Math.floor(z / CHUNK_SIZE);
    const c = this.getChunk(cx, cz);
    const lx = x - cx * CHUNK_SIZE;
    const lz = z - cz * CHUNK_SIZE;
    c.set(lx, y, lz, v);
    c.dirty = true;
    if (track) this.edits[x + "," + y + "," + z] = v;
    // mark neighbor chunks dirty if on a boundary
    if (lx === 0) this._markDirty(cx - 1, cz);
    if (lx === CHUNK_SIZE - 1) this._markDirty(cx + 1, cz);
    if (lz === 0) this._markDirty(cx, cz - 1);
    if (lz === CHUNK_SIZE - 1) this._markDirty(cx, cz + 1);
  }

  _markDirty(cx, cz) {
    const c = this.chunks.get(key(cx, cz));
    if (c) c.dirty = true;
  }

  // ----- terrain generation -----
  generateChunk(chunk) {
    const baseX = chunk.cx * CHUNK_SIZE;
    const baseZ = chunk.cz * CHUNK_SIZE;
    for (let lx = 0; lx < CHUNK_SIZE; lx++) {
      for (let lz = 0; lz < CHUNK_SIZE; lz++) {
        const wx = baseX + lx;
        const wz = baseZ + lz;
        const info = this.biomeAt(wx, wz);
        const biome = info.biome;
        const h = this.surfaceHeight(wx, wz, biome);
        for (let y = 0; y <= Math.max(h, SEA_LEVEL); y++) {
          let block = AIR;
          if (y === 0) {
            block = this.BEDROCK;
          } else if (y < h - 4) {
            block = this.STONE;
          } else if (y < h) {
            block = biome.subsurface;
          } else if (y === h) {
            block = biome.surface;
            // mountain rock/snow caps
            if (biome === BIOMES.MOUNTAINS) {
              if (h - SEA_LEVEL > (biome.snowAbove || 999)) block = this.SNOW;
              else if (h - SEA_LEVEL > (biome.stoneAbove || 999)) block = this.STONE;
            }
            // underwater surfaces become sand
            if (h < SEA_LEVEL) block = this.SAND;
          }
          // carve caves below surface
          if (block === this.STONE && y < h - 2) {
            const cave = this.caveNoise.fbm(wx * 0.05, wz * 0.05 + y * 0.05, 2);
            const cave2 = this.caveNoise.noise2D(wx * 0.04 + y, wz * 0.04);
            if (cave > 0.55 && cave2 > 0.3 && y > 3) block = AIR;
          }
          if (block !== AIR) chunk.set(lx, y, lz, block);
          // water fill
          if (block === AIR && y <= SEA_LEVEL && y > h) {
            chunk.set(lx, y, lz, this.WATER);
          }
        }
        // ores in stone
        this._placeOres(chunk, lx, lz, wx, wz, h);
        // decorations
        if (h >= SEA_LEVEL) {
          this._decorate(chunk, lx, lz, wx, wz, h, biome);
        }
      }
    }
    chunk.generated = true;
    // apply player edits that fall inside this chunk
    this._applyEdits(chunk);
    chunk.dirty = true;
  }

  _placeOres(chunk, lx, lz, wx, wz, h) {
    const veins = [
      { id: byName("Coal Ore"), max: 60, chance: 0.018 },
      { id: byName("Iron Ore"), max: 45, chance: 0.012 },
      { id: byName("Gold Ore"), max: 28, chance: 0.006 },
      { id: byName("Redstone Ore"), max: 22, chance: 0.006 },
      { id: byName("Diamond Ore"), max: 16, chance: 0.004 },
      { id: byName("Emerald Ore"), max: 30, chance: 0.002 },
    ];
    for (let y = 2; y < Math.min(h - 2, 64); y++) {
      if (chunk.get(lx, y, lz) !== this.STONE) continue;
      const r = hashFloat(wx * 31 + y, wz * 17 + y * 7, this.seed + 900);
      for (const v of veins) {
        if (y <= v.max && r < v.chance) {
          chunk.set(lx, y, lz, v.id);
          break;
        }
      }
    }
  }

  _decorate(chunk, lx, lz, wx, wz, h, biome) {
    if (chunk.get(lx, h, lz) !== biome.surface) return;
    const r = hashFloat(wx, wz, this.seed + 700);
    // trees
    if (biome.treeDensity && r < biome.treeDensity) {
      this._placeTree(chunk, lx, h + 1, lz, biome);
    } else if (biome.cactusDensity && r > 1 - biome.cactusDensity) {
      const ch = 1 + Math.floor(hashFloat(wx, wz, this.seed + 750) * 3);
      for (let i = 0; i < ch; i++) chunk.set(lx, h + 1 + i, lz, this.CACTUS);
    }
  }

  _placeTree(chunk, lx, y, lz, biome) {
    const th = 4 + Math.floor(hashFloat(lx + chunk.cx * 99, lz + chunk.cz * 99, this.seed) * 3);
    for (let i = 0; i < th; i++) chunk.set(lx, y + i, lz, this.LOG);
    const top = y + th;
    // leaf canopy (place within chunk bounds; edges handled by neighbor merges)
    for (let dy = -2; dy <= 1; dy++) {
      const radius = dy >= 0 ? 1 : 2;
      for (let dx = -radius; dx <= radius; dx++) {
        for (let dz = -radius; dz <= radius; dz++) {
          if (dx === 0 && dz === 0 && dy < 1) continue;
          const px = lx + dx;
          const pz = lz + dz;
          if (px < 0 || px >= CHUNK_SIZE || pz < 0 || pz >= CHUNK_SIZE) continue;
          if (Math.abs(dx) === radius && Math.abs(dz) === radius && dy < 0) continue;
          if (chunk.get(px, top + dy, pz) === AIR) chunk.set(px, top + dy, pz, this.LEAVES);
        }
      }
    }
  }

  _applyEdits(chunk) {
    const baseX = chunk.cx * CHUNK_SIZE;
    const baseZ = chunk.cz * CHUNK_SIZE;
    for (const k in this.edits) {
      const [x, y, z] = k.split(",").map(Number);
      if (x >= baseX && x < baseX + CHUNK_SIZE && z >= baseZ && z < baseZ + CHUNK_SIZE) {
        chunk.set(x - baseX, y, z - baseZ, this.edits[k]);
      }
    }
  }

  // ----- meshing -----
  buildMesh(chunk, atlas, materials) {
    const baseX = chunk.cx * CHUNK_SIZE;
    const baseZ = chunk.cz * CHUNK_SIZE;
    const opaque = { pos: [], norm: [], uv: [], col: [], idx: [] };
    const trans = { pos: [], norm: [], uv: [], col: [], idx: [] };

    const self = this;
    function solidAt(x, y, z) {
      return isOpaque(self.getBlock(x, y, z));
    }

    for (let y = 0; y < WORLD_HEIGHT; y++) {
      for (let lz = 0; lz < CHUNK_SIZE; lz++) {
        for (let lx = 0; lx < CHUNK_SIZE; lx++) {
          const id = chunk.get(lx, y, lz);
          if (id === AIR) continue;
          const block = BLOCKS[id];
          const wx = baseX + lx;
          const wz = baseZ + lz;
          const target = block.transparent || block.liquid ? trans : opaque;
          for (let f = 0; f < 6; f++) {
            const face = FACES[f];
            const nx = wx + face.n[0];
            const ny = y + face.n[1];
            const nz = wz + face.n[2];
            const neighbor = this.getBlock(nx, ny, nz);
            // Cull face if neighbor is solid-opaque, or if neighbor is the
            // same transparent block type (water-water, glass-glass, leaf-leaf).
            if (isOpaque(neighbor)) continue;
            if (neighbor === id && block.transparent) continue;
            this._emitFace(target, atlas, block, f, face, lx, y, lz, solidAt, wx, wz);
          }
        }
      }
    }

    chunk.opaqueMesh = this._geometry(opaque, materials.opaque);
    chunk.transMesh = this._geometry(trans, materials.trans);
    if (chunk.opaqueMesh) chunk.opaqueMesh.position.set(baseX, 0, baseZ);
    if (chunk.transMesh) chunk.transMesh.position.set(baseX, 0, baseZ);
    chunk.dirty = false;
  }

  _emitFace(t, atlas, block, f, face, lx, y, lz, solidAt, wx, wz) {
    const ti = faceTexture(block, f);
    const [u0, v0, u1, v1] = atlas.uv(ti);
    const start = t.pos.length / 3;
    const corners = face.corners;
    // UV per corner (matches corner order)
    const uvs = [[u0, v0], [u0, v1], [u1, v1], [u1, v0]];
    // base shading per face direction for fake lighting
    let shade = 1.0;
    if (f === 2) shade = 1.0; // top brightest
    else if (f === 3) shade = 0.55; // bottom darkest
    else if (f === 0 || f === 1) shade = 0.8;
    else shade = 0.7;

    for (let i = 0; i < 4; i++) {
      const c = corners[i];
      t.pos.push(lx + c[0], y + c[1], lz + c[2]);
      t.norm.push(face.n[0], face.n[1], face.n[2]);
      t.uv.push(uvs[i][0], uvs[i][1]);
      // ambient occlusion based on the three blocks around this vertex
      const ao = this._vertexAO(face, c, wx, y, wz, solidAt);
      const s = shade * ao;
      t.col.push(s, s, s);
    }
    t.idx.push(start, start + 1, start + 2, start, start + 2, start + 3);
  }

  _vertexAO(face, corner, wx, y, wz, solidAt) {
    // Sample the two edge neighbors and the corner neighbor for this vertex.
    const n = face.n;
    // build two tangent axes perpendicular to normal
    let ax, az, ay;
    if (n[0] !== 0) {
      ax = [0, 1, 0];
      az = [0, 0, 1];
    } else if (n[1] !== 0) {
      ax = [1, 0, 0];
      az = [0, 0, 1];
    } else {
      ax = [1, 0, 0];
      az = [0, 1, 0];
    }
    // direction of corner offset along tangents (-1 or +1)
    const du = corner[0] * ax[0] + corner[1] * ax[1] + corner[2] * ax[2] ? 1 : -1;
    const dv = corner[0] * az[0] + corner[1] * az[1] + corner[2] * az[2] ? 1 : -1;
    // position of the face's outer cell
    const fx = wx + n[0];
    const fy = y + n[1];
    const fz = wz + n[2];
    const side1 = solidAt(fx + ax[0] * du, fy + ax[1] * du, fz + ax[2] * du);
    const side2 = solidAt(fx + az[0] * dv, fy + az[1] * dv, fz + az[2] * dv);
    const cornerB = solidAt(
      fx + ax[0] * du + az[0] * dv,
      fy + ax[1] * du + az[1] * dv,
      fz + ax[2] * du + az[2] * dv
    );
    let occ;
    if (side1 && side2) occ = 0;
    else occ = 3 - ((side1 ? 1 : 0) + (side2 ? 1 : 0) + (cornerB ? 1 : 0));
    // map 0..3 to brightness 0.45..1.0
    return 0.45 + (occ / 3) * 0.55;
  }

  _geometry(data, material) {
    if (data.pos.length === 0) return null;
    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.Float32BufferAttribute(data.pos, 3));
    geo.setAttribute("normal", new THREE.Float32BufferAttribute(data.norm, 3));
    geo.setAttribute("uv", new THREE.Float32BufferAttribute(data.uv, 2));
    geo.setAttribute("color", new THREE.Float32BufferAttribute(data.col, 3));
    geo.setIndex(data.idx);
    geo.computeBoundingSphere();
    const mesh = new THREE.Mesh(geo, material);
    mesh.frustumCulled = true;
    return mesh;
  }

  // Create the two shared materials used by all chunk meshes.
  static createMaterials(THREELib, atlas) {
    const opaque = new THREELib.MeshBasicMaterial({
      map: atlas.texture,
      vertexColors: true,
    });
    const trans = new THREELib.MeshBasicMaterial({
      map: atlas.texture,
      vertexColors: true,
      transparent: true,
      alphaTest: 0.1,
      depthWrite: true,
    });
    return { opaque, trans };
  }

  // Highest non-air block at column (for spawn / mob placement)
  columnTop(x, z) {
    for (let y = WORLD_HEIGHT - 1; y >= 0; y--) {
      const b = this.getBlock(x, y, z);
      if (b !== AIR && !BLOCKS[b].liquid) return y;
    }
    return SEA_LEVEL;
  }

  // Serialize player edits + meta for saving.
  serialize() {
    return { seed: this.seed, edits: this.edits };
  }

  load(state) {
    this.setSeed(state.seed || this.seed);
    this.edits = state.edits || {};
    // discard cached chunks so they regenerate with edits applied
    this.chunks.clear();
  }
}

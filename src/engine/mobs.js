// Mobs: passive animals (Pig, Sheep, Cow, Chicken) and hostile Zombies.
// Each mob is a small group of colored boxes with basic wander/seek AI,
// gravity + ground collision against the voxel world, and combat.
import * as THREE from "../../vendor/three.module.js";
import { BLOCKS, AIR } from "./blocks.js";
import { WORLD_HEIGHT } from "./world.js";
import * as I from "./items.js";

const TYPES = {
  pig: { color: 0xf0a0a8, hostile: false, hp: 10, speed: 1.6, h: 0.9, w: 0.9, drop: I.PORKCHOP },
  sheep: { color: 0xeeeeee, hostile: false, hp: 8, speed: 1.4, h: 1.1, w: 0.9, drop: null },
  cow: { color: 0x4a3a2a, hostile: false, hp: 10, speed: 1.4, h: 1.2, w: 1.0, drop: I.PORKCHOP },
  chicken: { color: 0xf5f0d0, hostile: false, hp: 4, speed: 1.6, h: 0.6, w: 0.5, drop: null },
  zombie: { color: 0x3a7a4a, hostile: true, hp: 20, speed: 2.2, h: 1.9, w: 0.7, drop: null, dmg: 3 },
};

function box(w, h, d, color, x, y, z) {
  const geo = new THREE.BoxGeometry(w, h, d);
  const mat = new THREE.MeshLambertMaterial({ color });
  const m = new THREE.Mesh(geo, mat);
  m.position.set(x, y, z);
  return m;
}

function buildModel(type) {
  const def = TYPES[type];
  const g = new THREE.Group();
  const c = def.color;
  if (type === "zombie") {
    g.add(box(0.5, 0.5, 0.5, 0xc9a36b, 0, 1.45, 0)); // head (skin)
    g.add(box(0.5, 0.7, 0.3, c, 0, 0.95, 0)); // torso
    g.add(box(0.18, 0.7, 0.25, c, -0.34, 0.95, 0)); // arms
    g.add(box(0.18, 0.7, 0.25, c, 0.34, 0.95, 0));
    g.add(box(0.22, 0.6, 0.25, 0x3a4a8a, -0.13, 0.3, 0)); // legs
    g.add(box(0.22, 0.6, 0.25, 0x3a4a8a, 0.13, 0.3, 0));
  } else if (type === "chicken") {
    g.add(box(0.4, 0.4, 0.5, c, 0, 0.4, 0)); // body
    g.add(box(0.3, 0.3, 0.3, c, 0, 0.7, 0.2)); // head
    g.add(box(0.1, 0.15, 0.1, 0xe0a020, 0, 0.62, 0.4)); // beak
    g.add(box(0.1, 0.3, 0.1, 0xe0a020, -0.1, 0.1, 0)); // legs
    g.add(box(0.1, 0.3, 0.1, 0xe0a020, 0.1, 0.1, 0));
  } else {
    // generic quadruped
    g.add(box(def.w, def.h * 0.6, def.w * 1.4, c, 0, def.h * 0.6, 0)); // body
    g.add(box(def.w * 0.6, def.h * 0.5, def.w * 0.6, c, 0, def.h * 0.75, def.w * 0.8)); // head
    const lc = c;
    const ly = def.h * 0.25;
    for (const [lx, lz] of [[-1, 1], [1, 1], [-1, -1], [1, -1]]) {
      g.add(box(0.2, def.h * 0.5, 0.2, lc, lx * def.w * 0.3, ly, lz * def.w * 0.45));
    }
    if (type === "pig") g.add(box(0.18, 0.18, 0.1, 0xe08890, 0, def.h * 0.75, def.w * 1.1)); // snout
  }
  return g;
}

let MOB_ID = 1;

export class Mob {
  constructor(type, x, y, z) {
    this.id = MOB_ID++;
    this.type = type;
    this.def = TYPES[type];
    this.hostile = this.def.hostile;
    this.hp = this.def.hp;
    this.pos = new THREE.Vector3(x, y, z);
    this.vel = new THREE.Vector3();
    this.yaw = Math.random() * Math.PI * 2;
    this.onGround = false;
    this.wanderTimer = 0;
    this.target = null; // wander direction
    this.attackCooldown = 0;
    this.hurtFlash = 0;
    this.mesh = buildModel(type);
    this.mesh.position.copy(this.pos);
    this.dead = false;
  }

  update(dt, world, player, sounds) {
    const def = this.def;
    this.attackCooldown = Math.max(0, this.attackCooldown - dt);
    this.hurtFlash = Math.max(0, this.hurtFlash - dt);

    const toPlayer = player.pos.clone().sub(this.pos);
    const dist = toPlayer.length();

    let moveDir = new THREE.Vector3();
    if (this.hostile && dist < 16) {
      // seek player
      moveDir.copy(toPlayer);
      moveDir.y = 0;
      if (moveDir.lengthSq() > 0) moveDir.normalize();
      this.yaw = Math.atan2(moveDir.x, moveDir.z);
      if (dist < 1.4 && this.attackCooldown === 0) {
        player.damage(def.dmg || 2);
        this.attackCooldown = 1.0;
        if (sounds) sounds.play("hurt");
      }
    } else {
      // wander
      this.wanderTimer -= dt;
      if (this.wanderTimer <= 0) {
        this.wanderTimer = 2 + Math.random() * 3;
        if (Math.random() < 0.4) {
          this.target = null; // idle
        } else {
          this.yaw = Math.random() * Math.PI * 2;
          this.target = new THREE.Vector3(Math.sin(this.yaw), 0, Math.cos(this.yaw));
        }
      }
      if (this.target) moveDir.copy(this.target);
    }

    const speed = def.speed;
    this.vel.x = moveDir.x * speed;
    this.vel.z = moveDir.z * speed;

    // gravity
    this.vel.y -= 24 * dt;

    // attempt to step up one block if blocked horizontally
    const nx = this.pos.x + this.vel.x * dt;
    const nz = this.pos.z + this.vel.z * dt;
    if (this._blocked(world, nx, this.pos.y, nz)) {
      // try jump
      if (this.onGround && !this._blocked(world, nx, this.pos.y + 1, nz)) {
        this.vel.y = 8;
      } else {
        this.vel.x = 0;
        this.vel.z = 0;
      }
    }

    this.pos.x += this.vel.x * dt;
    this.pos.z += this.vel.z * dt;
    this.pos.y += this.vel.y * dt;

    // ground collision
    this.onGround = false;
    const feetY = Math.floor(this.pos.y);
    const below = world.getBlock(Math.floor(this.pos.x), feetY - 1, Math.floor(this.pos.z));
    if (below !== AIR && BLOCKS[below].solid) {
      if (this.pos.y < feetY) {
        this.pos.y = feetY;
        this.vel.y = 0;
        this.onGround = true;
      }
    }
    // also stop if inside a solid block (pushed up)
    const inBlock = world.getBlock(Math.floor(this.pos.x), Math.floor(this.pos.y), Math.floor(this.pos.z));
    if (inBlock !== AIR && BLOCKS[inBlock].solid) {
      this.pos.y = Math.ceil(this.pos.y);
      this.vel.y = 0;
      this.onGround = true;
    }
    if (this.pos.y < -20) this.dead = true;

    // sync mesh
    this.mesh.position.copy(this.pos);
    this.mesh.rotation.y = this.yaw;
    // simple bob animation
    const t = performance.now() * 0.005;
    if (this.vel.x !== 0 || this.vel.z !== 0) {
      this.mesh.children.forEach((c, i) => {
        if (c.position.y < 0.5) c.rotation.x = Math.sin(t + i) * 0.4;
      });
    }
    // hurt flash tint
    const emissive = this.hurtFlash > 0;
    this.mesh.traverse((o) => {
      if (o.material) o.material.emissive && o.material.emissive.setHex(emissive ? 0x661111 : 0x000000);
    });
  }

  _blocked(world, x, y, z) {
    const b1 = world.getBlock(Math.floor(x), Math.floor(y), Math.floor(z));
    const b2 = world.getBlock(Math.floor(x), Math.floor(y + 1), Math.floor(z));
    return (b1 !== AIR && BLOCKS[b1].solid) || (b2 !== AIR && BLOCKS[b2].solid);
  }

  hurt(n, sounds) {
    this.hp -= n;
    this.hurtFlash = 0.3;
    if (sounds) sounds.play("mob_hurt");
    if (this.hp <= 0) this.dead = true;
  }
}

export class MobManager {
  constructor(world, scene) {
    this.world = world;
    this.scene = scene;
    this.mobs = [];
    this.maxMobs = 24;
    this.spawnTimer = 0;
  }

  update(dt, player, sounds, isNight) {
    this.spawnTimer -= dt;
    if (this.spawnTimer <= 0) {
      this.spawnTimer = 3;
      this._trySpawn(player, isNight);
    }
    for (const mob of this.mobs) {
      mob.update(dt, this.world, player, sounds);
    }
    // cull dead / far mobs
    for (let i = this.mobs.length - 1; i >= 0; i--) {
      const m = this.mobs[i];
      const far = m.pos.distanceTo(player.pos) > 90;
      if (m.dead || far) {
        if (m.dead && m.def.drop && player) {
          // drop handled by caller via event; here we just give to player
          this._drop = this._drop || [];
          this._drop.push(m.def.drop);
        }
        this.scene.remove(m.mesh);
        this.mobs.splice(i, 1);
      }
    }
  }

  // returns and clears pending drops (item ids) from dead mobs
  collectDrops() {
    const d = this._drop || [];
    this._drop = [];
    return d;
  }

  _trySpawn(player, isNight) {
    if (this.mobs.length >= this.maxMobs) return;
    const angle = Math.random() * Math.PI * 2;
    const r = 24 + Math.random() * 20;
    const x = Math.floor(player.pos.x + Math.cos(angle) * r);
    const z = Math.floor(player.pos.z + Math.sin(angle) * r);
    const top = this.world.columnTop(x, z);
    if (top <= 0) return;
    const y = top + 1;
    // hostile at night, passive in day
    let type;
    if (isNight && Math.random() < 0.6) type = "zombie";
    else {
      const passive = ["pig", "sheep", "cow", "chicken"];
      type = passive[Math.floor(Math.random() * passive.length)];
    }
    const mob = new Mob(type, x + 0.5, y, z + 0.5);
    this.mobs.push(mob);
    this.scene.add(mob.mesh);
  }

  // Find the closest mob the player is looking at within reach (for attacks).
  hitMob(player, reach = 4) {
    const origin = player.camera.position.clone();
    const dir = new THREE.Vector3();
    player.camera.getWorldDirection(dir);
    let best = null;
    let bestT = reach;
    for (const mob of this.mobs) {
      const center = mob.pos.clone();
      center.y += mob.def.h * 0.6;
      const toMob = center.clone().sub(origin);
      const t = toMob.dot(dir);
      if (t < 0 || t > reach) continue;
      const closest = origin.clone().add(dir.clone().multiplyScalar(t));
      if (closest.distanceTo(center) < mob.def.w * 0.7 + 0.4 && t < bestT) {
        best = mob;
        bestT = t;
      }
    }
    return best;
  }

  clear() {
    for (const m of this.mobs) this.scene.remove(m.mesh);
    this.mobs = [];
  }
}

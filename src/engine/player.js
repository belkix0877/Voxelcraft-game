// Player controller: pointer-lock mouse look, WASD movement, gravity/jump,
// AABB collision against the voxel world, swimming, fly/creative toggle, and
// block ray casting (DDA) for breaking/placing.
import * as THREE from "../../vendor/three.module.js";
import { BLOCKS, AIR } from "./blocks.js";
import { WORLD_HEIGHT } from "./world.js";

const WIDTH = 0.6;
const HEIGHT = 1.8;
const EYE = 1.62;
const GRAVITY = 28;
const JUMP = 9.0;
const WALK = 4.8;
const RUN = 7.2;
const FLY = 12.0;
const REACH = 6;

export class Player {
  constructor(world, camera) {
    this.world = world;
    this.camera = camera;
    this.pos = new THREE.Vector3(0, 80, 0); // feet position
    this.vel = new THREE.Vector3();
    this.yaw = 0;
    this.pitch = 0;
    this.onGround = false;
    this.inWater = false;
    this.fly = false;
    this.sprint = false;
    this.health = 20;
    this.maxHealth = 20;
    this.hunger = 20;
    this.gameMode = "survival"; // or "creative"
    this._fallStart = null;
    this.keys = {};
  }

  setLook(yaw, pitch) {
    this.yaw = yaw;
    this.pitch = Math.max(-Math.PI / 2 + 0.01, Math.min(Math.PI / 2 - 0.01, pitch));
  }

  addLook(dx, dy) {
    this.setLook(this.yaw - dx, this.pitch - dy);
  }

  forwardVector() {
    return new THREE.Vector3(-Math.sin(this.yaw), 0, -Math.cos(this.yaw));
  }

  rightVector() {
    return new THREE.Vector3(Math.cos(this.yaw), 0, -Math.sin(this.yaw));
  }

  update(dt) {
    dt = Math.min(dt, 0.05); // clamp to avoid tunneling on lag spikes
    const creative = this.gameMode === "creative";
    this.fly = creative ? this.fly : false;

    // determine medium
    const feetBlock = this.world.getBlock(
      Math.floor(this.pos.x),
      Math.floor(this.pos.y + 0.2),
      Math.floor(this.pos.z)
    );
    this.inWater = BLOCKS[feetBlock] && BLOCKS[feetBlock].liquid;

    const dir = new THREE.Vector3();
    const fwd = this.forwardVector();
    const right = this.rightVector();
    if (this.keys["w"]) dir.add(fwd);
    if (this.keys["s"]) dir.sub(fwd);
    if (this.keys["d"]) dir.add(right);
    if (this.keys["a"]) dir.sub(right);
    dir.y = 0;
    if (dir.lengthSq() > 0) dir.normalize();

    const speed = (this.fly ? FLY : this.sprint ? RUN : WALK) * (this.inWater ? 0.5 : 1);

    if (this.fly) {
      this.vel.x = dir.x * speed;
      this.vel.z = dir.z * speed;
      this.vel.y = 0;
      if (this.keys[" "]) this.vel.y = speed;
      if (this.keys["shift"]) this.vel.y = -speed;
    } else {
      // horizontal acceleration toward target
      const accel = this.onGround ? 12 : 4;
      this.vel.x += (dir.x * speed - this.vel.x) * Math.min(1, accel * dt);
      this.vel.z += (dir.z * speed - this.vel.z) * Math.min(1, accel * dt);

      if (this.inWater) {
        this.vel.y -= GRAVITY * 0.25 * dt;
        this.vel.y = Math.max(this.vel.y, -4);
        if (this.keys[" "]) this.vel.y = 4; // swim up
      } else {
        this.vel.y -= GRAVITY * dt;
        if (this.keys[" "] && this.onGround) {
          this.vel.y = JUMP;
          this.onGround = false;
        }
      }
    }

    // integrate with per-axis collision
    this._moveAxis("x", this.vel.x * dt);
    this._moveAxis("z", this.vel.z * dt);
    const before = this.pos.y;
    this.onGround = false;
    this._moveAxis("y", this.vel.y * dt);

    // fall damage
    if (!creative && !this.inWater) {
      if (this.vel.y < 0 && !this.onGround && this._fallStart === null) {
        this._fallStart = before;
      }
      if (this.onGround && this._fallStart !== null) {
        const fell = this._fallStart - this.pos.y;
        if (fell > 4) this.damage(Math.floor(fell - 3));
        this._fallStart = null;
      }
    } else {
      this._fallStart = null;
    }

    // cactus / void damage
    if (this.pos.y < -10) this.damage(2);

    // update camera
    this.camera.position.set(this.pos.x, this.pos.y + EYE, this.pos.z);
    this.camera.rotation.order = "YXZ";
    this.camera.rotation.y = this.yaw;
    this.camera.rotation.x = this.pitch;
  }

  _moveAxis(axis, amount) {
    if (amount === 0) return;
    this.pos[axis] += amount;
    if (this._collides()) {
      // step back to contact
      const sign = Math.sign(amount);
      // binary-search back out of the block
      let step = amount;
      this.pos[axis] -= step;
      // move in small increments until just before collision
      const inc = sign * 0.05;
      let moved = 0;
      while (Math.abs(moved) < Math.abs(amount)) {
        this.pos[axis] += inc;
        if (this._collides()) {
          this.pos[axis] -= inc;
          break;
        }
        moved += inc;
      }
      if (axis === "y") {
        if (sign < 0) this.onGround = true;
        this.vel.y = 0;
      } else {
        this.vel[axis] = 0;
      }
    }
  }

  _collides() {
    const minX = Math.floor(this.pos.x - WIDTH / 2);
    const maxX = Math.floor(this.pos.x + WIDTH / 2);
    const minY = Math.floor(this.pos.y);
    const maxY = Math.floor(this.pos.y + HEIGHT - 0.01);
    const minZ = Math.floor(this.pos.z - WIDTH / 2);
    const maxZ = Math.floor(this.pos.z + WIDTH / 2);
    for (let x = minX; x <= maxX; x++) {
      for (let y = minY; y <= maxY; y++) {
        for (let z = minZ; z <= maxZ; z++) {
          const b = this.world.getBlock(x, y, z);
          if (b !== AIR && BLOCKS[b].solid) return true;
        }
      }
    }
    return false;
  }

  damage(n) {
    if (this.gameMode === "creative") return;
    this.health = Math.max(0, this.health - n);
  }

  heal(n) {
    this.health = Math.min(this.maxHealth, this.health + n);
  }

  // DDA ray cast from camera. Returns { block:[x,y,z], place:[x,y,z], id } or null.
  raycast() {
    const origin = this.camera.position.clone();
    const dir = new THREE.Vector3();
    this.camera.getWorldDirection(dir);
    let x = Math.floor(origin.x);
    let y = Math.floor(origin.y);
    let z = Math.floor(origin.z);
    const stepX = Math.sign(dir.x);
    const stepY = Math.sign(dir.y);
    const stepZ = Math.sign(dir.z);
    const tDeltaX = dir.x !== 0 ? Math.abs(1 / dir.x) : Infinity;
    const tDeltaY = dir.y !== 0 ? Math.abs(1 / dir.y) : Infinity;
    const tDeltaZ = dir.z !== 0 ? Math.abs(1 / dir.z) : Infinity;
    const fracX = stepX > 0 ? 1 - (origin.x - Math.floor(origin.x)) : origin.x - Math.floor(origin.x);
    const fracY = stepY > 0 ? 1 - (origin.y - Math.floor(origin.y)) : origin.y - Math.floor(origin.y);
    const fracZ = stepZ > 0 ? 1 - (origin.z - Math.floor(origin.z)) : origin.z - Math.floor(origin.z);
    let tMaxX = dir.x !== 0 ? tDeltaX * fracX : Infinity;
    let tMaxY = dir.y !== 0 ? tDeltaY * fracY : Infinity;
    let tMaxZ = dir.z !== 0 ? tDeltaZ * fracZ : Infinity;
    let face = [0, 0, 0];
    let t = 0;
    while (t <= REACH) {
      const b = this.world.getBlock(x, y, z);
      if (b !== AIR && BLOCKS[b].solid !== false && b !== this.world.WATER) {
        return {
          block: [x, y, z],
          place: [x + face[0], y + face[1], z + face[2]],
          id: b,
        };
      }
      if (tMaxX < tMaxY && tMaxX < tMaxZ) {
        x += stepX;
        t = tMaxX;
        tMaxX += tDeltaX;
        face = [-stepX, 0, 0];
      } else if (tMaxY < tMaxZ) {
        y += stepY;
        t = tMaxY;
        tMaxY += tDeltaY;
        face = [0, -stepY, 0];
      } else {
        z += stepZ;
        t = tMaxZ;
        tMaxZ += tDeltaZ;
        face = [0, 0, -stepZ];
      }
    }
    return null;
  }

  serialize() {
    return {
      pos: [this.pos.x, this.pos.y, this.pos.z],
      yaw: this.yaw,
      pitch: this.pitch,
      health: this.health,
      hunger: this.hunger,
      gameMode: this.gameMode,
    };
  }

  load(s) {
    if (!s) return;
    this.pos.set(s.pos[0], s.pos[1], s.pos[2]);
    this.yaw = s.yaw || 0;
    this.pitch = s.pitch || 0;
    this.health = s.health !== undefined ? s.health : 20;
    this.hunger = s.hunger !== undefined ? s.hunger : 20;
    this.gameMode = s.gameMode || "survival";
  }
}

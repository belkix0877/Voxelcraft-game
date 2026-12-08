// Voxelcraft data: player movement and world rules. Plain data only (JSON-shaped) — no code.
// speeds in blocks/second, accelerations in blocks/second², times in seconds
VC.data('player', {
  "dayLength": 600,
  "reach": 5,
  "gravity": 28,
  "terminalVelocity": 40,
  "walkSpeed": 4.3, "sprintSpeed": 5.7, "sneakSpeed": 1.3, "swimSpeed": 2.4, "lavaSpeed": 1.4,
  "flySpeed": 10.5, "flySprintSpeed": 18,
  "jumpVelocity": 8.6, "boardJumpVelocity": 9.2,
  "coyoteTime": 0.1,
  "jumpBuffer": 0.12,
  "safeFall": 3.5
});

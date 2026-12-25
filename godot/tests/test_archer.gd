extends RefCounted
## the skeleton's bow: it hangs until it has seen you, and drawing it can be read from afar

class Archer extends Node3D:          # what MobModel reads of a creature
	var type := "skeleton"; var yaw := 0.0; var hspeed := 0.0; var speed := 2.3; var dead := 0.0; var hurt := 0.0; var burn := 0.0
	var sheared := false; var size := 2; var vel_y := 0.0; var on_ground := true; var chasing := false; var looking := false
	var look_at := Vector3.ZERO; var head_y := 1.5; var attack_anim := 0.0; var draw := 0.0; var sky := 1.0; var blk := 0.0

func _hand(m: MobModel, tag: String, at: Vector3) -> Vector3:
	var i := m.part_index(tag)
	return m.skel.get_bone_pose(i) * at          # (the parts hang off nothing: their pose is the model's space)

func _hold(m: MobModel, a: Archer, secs: float) -> void:
	for i in int(secs * 60): m.animate(a, 1.0 / 60)

func _glow(m: MobModel) -> float:
	var g = m.mat.get_shader_parameter("cold_glow")
	return 0.0 if g == null else float(g)

func test_the_bow_hangs_then_is_levelled_and_drawn() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var a := Archer.new()
	tree.root.add_child(a)
	var m := MobModel.new("skeleton")
	a.add_child(m)
	const GRIP := Vector3(0, 0, 0.65)       # in the bow arm
	const STRING := Vector3(0, 0, 0.54)
	const FINGERS := Vector3(0, 0, 0.70)    # in the other
	var err := ""
	_hold(m, a, 1.0)
	var hangs := _hand(m, "armL", GRIP)
	if err == "" and (hangs.y > 1.0): err = "the bow doesn't hang at rest: %.2f high" % hangs.y
	a.chasing = true
	a.looking = true
	a.look_at = Vector3(0, 1.5, 10)
	_hold(m, a, 1.0)
	var ready := _hand(m, "armL", GRIP)
	if err == "" and (ready.y < hangs.y + 0.12): err = "it doesn't raise the bow once it has seen you"
	a.draw = 0.45
	_hold(m, a, 0.1)
	var gap := _hand(m, "armR", FINGERS).distance_to(_hand(m, "armL", STRING))
	if err == "" and (gap > 0.2): err = "the free hand is %.2f from the string" % gap
	a.draw = 1.0
	_hold(m, a, 0.5)
	var grip := _hand(m, "armL", GRIP)
	if err == "" and (absf(grip.y - 1.44) > 0.12 or grip.z < 0.55): err = "the bow isn't levelled at you: %s" % grip
	if err == "" and (_hand(m, "armR", FINGERS).z > _hand(m, "armL", STRING).z - 0.15): err = "the string hand doesn't pull back"
	if err == "" and (_glow(m) < 1.5): err = "its eyes don't flare"
	a.dead = 0.5
	a.draw = 0.0
	_hold(m, a, 0.1)
	if err == "" and (_glow(m) > 0.9): err = "its eyes still flare when it's dead"
	for i in 120:                           # (they go out as the skull lies there: test_bones_fall.gd)
		a.dead += 1.0 / 60                  # as in the game, where the time since its death runs on
		m.animate(a, 1.0 / 60)
	if err == "" and (_glow(m) > 0.03): err = "its eyes still shine when it's long dead"
	a.free()
	return err

extends RefCounted
## A pistol has no fore-end for the left hand: whoever holds one, the figure in the inventory has it in the right hand all the
## same, and the left arm is free.

func test_every_gun_in_the_inventorys_figure() -> String:
	var root: Node = Engine.get_main_loop().root
	var p: Control = preload("res://ui/player_preview.gd").new()
	root.add_child(p)
	var err := ""
	for id: int in Data.items:
		if err != "" or not Guns.is_gun({"id": id}): continue
		p.dress([null, null, null, null], Items.mk_stack(id, 1))
		if p._held == null or p._held.get_parent() != p.body.skel: err = "%s isn't in its hand" % Data.name_of(id)
		elif (p._gun_now.kind in GunBody.PISTOLS) != (p._gun_now.left == 0.0): err = "%s: the left hand holds on %.1f" % [Data.name_of(id), p._gun_now.left]
	p.queue_free()
	return err

extends RefCounted
## Core: data tables, block registry, settings, state machine, event bus.

func test_data_loaded() -> String:
	if Data.blocks.size() < 70: return "only %d blocks" % Data.blocks.size()
	if not Data.items.has(100): return "no stick item"
	if Data.recipes.size() < 50: return "only %d recipes" % Data.recipes.size()
	return ""

func test_block_tables() -> String:
	if Blocks.count != Data.blocks.size(): return "registry size"
	if Blocks.opaque[Blocks.STONE] != 1 or Blocks.opaque[Blocks.AIR] != 0: return "opaque flags"
	if Blocks.solid[Blocks.WATER] != 0: return "water solid"
	if Blocks.model[Blocks.TALL_GRASS] != Blocks.M_CROSS: return "plant model"
	if Blocks.emit[Blocks.TORCH] < 10: return "torch light"
	return ""

func test_event_bus() -> String:
	var got := []
	var fn := func(d): got.append(d.n)
	Events.on("t", fn)
	Events.emit_event("t", {"n": 1})
	Events.off("t", fn)
	Events.emit_event("t", {"n": 2})
	return "" if got == [1] else "got %s" % [got]

func test_state_machine() -> String:
	if Game.state != Game.State.MENU: return "not on menu"
	if Game.set_state(Game.State.PLAYING): return "menu jumped to playing"
	if not (Game.set_state(Game.State.LOADING) and Game.set_state(Game.State.PLAYING) and Game.set_state(Game.State.PAUSED) and Game.set_state(Game.State.MENU)):
		return "normal loop refused"
	return ""

func test_input_map() -> String:
	for a in ["move_forward", "jump", "attack", "use", "hotbar_9"]:
		if not InputMap.has_action(a) or InputMap.action_get_events(a).is_empty(): return "missing " + a
	return ""

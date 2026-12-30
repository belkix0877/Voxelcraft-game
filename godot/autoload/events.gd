extends Node
## Event bus. Gameplay announces what happened ("block_broken", "player_hurt"...), and the HUD,
## audio and effects listen. Gameplay never reaches into UI or audio nodes directly.
##   Events.on("block_broken", func(d): ...)      Events.emit_event("block_broken", {"pos": p})

var _listeners := {}
## while a creature is busy with a friend in your world (net/herd.gd), what it does to "the player" is told to them: true if it took it
var aside := Callable()

func on(event: String, fn: Callable) -> void:
	if not _listeners.has(event):
		_listeners[event] = []
	_listeners[event].append(fn)

func off(event: String, fn: Callable) -> void:
	if _listeners.has(event):
		_listeners[event].erase(fn)

func emit_event(event: String, data := {}) -> Dictionary:
	if aside.is_valid() and aside.call(event, data): return data
	if _listeners.has(event):
		for fn: Callable in _listeners[event].duplicate():
			# a listener whose object was freed is dropped (a lambda stays "valid" after its owner is gone)
			var o := fn.get_object()
			if not fn.is_valid() or (o == null and not fn.is_custom()) or (o != null and not is_instance_valid(o)):
				_listeners[event].erase(fn)
				continue
			fn.call(data)
			if data.get("stop", false):
				break
	return data

extends Node
## Event bus. Gameplay announces what happened ("block_broken", "player_hurt"...), and the HUD,
## audio and effects listen. Gameplay never reaches into UI or audio nodes directly.
##   Events.on("block_broken", func(d): ...)      Events.emit_event("block_broken", {"pos": p})

var _listeners := {}

func on(event: String, fn: Callable) -> void:
	if not _listeners.has(event):
		_listeners[event] = []
	_listeners[event].append(fn)

func off(event: String, fn: Callable) -> void:
	if _listeners.has(event):
		_listeners[event].erase(fn)

func emit_event(event: String, data := {}) -> Dictionary:
	if _listeners.has(event):
		for fn in _listeners[event].duplicate():
			if fn.is_valid():
				fn.call(data)
			if data.get("stop", false):
				break
	return data

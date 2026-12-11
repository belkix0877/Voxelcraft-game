class_name Perf
extends RefCounted
## Frame-time breakdown by system, shown in the F3 debug screen (and used by performance tests).
##   var t := Perf.start()  ...work...  Perf.add("world", t)
## Costs add up over a frame (many mobs → one "mobs" figure); main.gd calls flush() once per frame,
## which folds the frame's totals into smoothed averages in milliseconds.

static var ms := {}
static var _frame := {}

static func start() -> int:
	return Time.get_ticks_usec()

static func add(name: String, since_usec: int) -> void:
	_frame[name] = float(_frame.get(name, 0.0)) + float(Time.get_ticks_usec() - since_usec) / 1000.0

static func flush() -> void:
	for k in ms.keys():
		if not _frame.has(k):
			_frame[k] = 0.0
	for k in _frame:
		ms[k] = lerpf(float(ms.get(k, _frame[k])), float(_frame[k]), 0.1)
	_frame.clear()

static func text() -> String:
	var keys := ms.keys()
	keys.sort()
	var parts := []
	for k in keys:
		parts.append("%s %.1f" % [k, ms[k]])
	return " · ".join(parts)

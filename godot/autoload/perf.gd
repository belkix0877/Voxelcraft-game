class_name Perf
extends RefCounted
## Frame-time breakdown by system, shown in the F3 debug screen (and used by performance tests).
##   var t := Perf.start()  ...work...  Perf.add("world", t)
## Costs add up over a frame (many mobs → one "mobs" figure); main.gd calls flush() once per frame,
## which folds the frame's totals into smoothed averages in milliseconds.

static var ms := {}
## the worst single frame of each system over roughly the last second (decays 5% a frame). ms is a smoothed
## average, so a one-frame 70 ms hitch shows there as only ~7; the play test's stutter hid that way.
static var peak := {}
## the previous frame's raw totals (measurement scripts)
static var last := {}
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
		peak[k] = maxf(float(_frame[k]), float(peak.get(k, 0.0)) * 0.95)
	last = _frame.duplicate()
	_frame.clear()

static func text() -> String:
	var keys := ms.keys()
	keys.sort()
	var parts := []
	for k in keys:
		parts.append("%s %.1f" % [k, ms[k]])
	var out := " · ".join(parts)
	# the systems that recently had a slow frame (3 ms or more), worst first
	var slow := []
	for k in peak:
		if float(peak[k]) >= 3.0:
			slow.append([float(peak[k]), k])
	if not slow.is_empty():
		slow.sort_custom(func(a, b): return a[0] > b[0])
		var sp := []
		for e in slow.slice(0, 5):
			sp.append("%s %.0f" % [e[1], e[0]])
		out += "\nPeaks ms: " + " · ".join(sp)
	return out

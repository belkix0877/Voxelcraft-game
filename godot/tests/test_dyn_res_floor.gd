extends RefCounted
## Dynamic resolution's floor (main.gd dyn_res_floor): it never draws the world with fewer than DYN_MIN_LINES rows
## unless the chosen scale is already below that, and never drops below half.

const Main := preload("res://main.gd")

func test_retina_medium_keeps_720_rows() -> String:
	# the player's 2019 MacBook Pro: a 1840-row window, world at half density, render scale 1.0
	var k := Main.dyn_res_floor(0.5, 1840)
	var rows := 0.5 * k * 1840.0
	if rows < Main.DYN_MIN_LINES - 0.5: return "Retina Medium drops to %.0f rows" % rows
	if k > 0.8: return "floor %.2f leaves dynamic resolution almost nothing to do" % k
	return ""

func test_retina_low_barely_drops() -> String:
	# Low's render scale 0.8 on the same screen is already 736 rows: dynamic resolution may only trim it to 720
	var k := Main.dyn_res_floor(0.8 * 0.5, 1840)
	if k < 0.97: return "Low on Retina may still drop to %.0f rows" % (0.4 * k * 1840.0)
	return ""

func test_big_window_keeps_old_half_floor() -> String:
	# a 1440-row window at full density: half is 720 rows, so the old floor of 0.5 still holds
	var k := Main.dyn_res_floor(1.0, 1440)
	if absf(k - 0.5) > 0.001: return "1440 rows: floor %.3f, want 0.5" % k
	return ""

func test_never_below_half_or_above_one() -> String:
	for base in [0.25, 0.4, 0.5, 0.8, 1.0]:
		for h in [480, 720, 1080, 1840, 2160]:
			var k := Main.dyn_res_floor(base, h)
			if k < 0.5 or k > 1.0: return "base %.2f, %d rows: floor %.3f outside 0.5..1" % [base, h, k]
	return ""

func test_bad_input_falls_back() -> String:
	if Main.dyn_res_floor(0.0, 1080) != 0.5: return "zero base"
	if Main.dyn_res_floor(1.0, 0) != 0.5: return "zero height"
	return ""

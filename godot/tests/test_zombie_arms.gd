extends RefCounted
## The player wants no creature of ours taken for somebody else's: a zombie never holds both arms out in front of it
## (entities/mob_model.gd, zombie_arm).

func test_never_both_arms_out() -> String:
	for reach in [0.0, 0.5, 1.0]:
		for i in 60:
			var t := i * 0.37
			for step in [-1.0, 0.0, 1.0]:
				for attack in [0.0, 0.2, 0.5, 0.8, 1.0]:
					var other := MobModel.zombie_arm(false, reach, step, attack, t)
					if other < 0.45: return "the other arm comes up to %.2f (reach %.1f, blow %.1f)" % [other, reach, attack]
	return ""

func test_one_comes_up_when_you_are_near() -> String:
	var far := MobModel.zombie_arm(true, 0.0, 0.0, 0.0, 0.0)
	var near := MobModel.zombie_arm(true, 1.0, 0.0, 0.0, 0.0)
	if far < 1.1: return "from far off it reaches already: %.2f" % far
	if near > 0.4: return "it doesn't reach for you: %.2f" % near
	# and the blow comes down from above
	var high := 9.0
	var low := -9.0
	for i in 21:
		var a := MobModel.zombie_arm(true, 1.0, 0.0, 1.0 - i / 20.0, 0.0)
		high = minf(high, a)
		low = maxf(low, a)
	return "" if high < -0.6 and low > 0.3 else "the blow goes from %.2f to %.2f" % [high, low]

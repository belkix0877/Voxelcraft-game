extends RefCounted
## The wind that turns (world/breeze.gd): it wanders, goes round with a front, and nothing that leans in it ever jumps.

const DT := 1.0 / 60.0

func test_it_wanders_and_never_jumps() -> String:
	var way := Breeze.way; var carried := Breeze.carried; var wind := Breeze.wind
	var err := ""
	var least := INF; var most := -INF
	Breeze.carried = Vector2.ZERO
	Breeze.set_out(Breeze.heading(3.0, 4242))
	var was := Breeze.way; var ran := Breeze._run; var clouds := CloudSky.drift(0.0, 4242)
	for i in 60 * 1200:                # a whole day, and a clock set forward at noon
		var when := 3.0 + i / 72000.0 + (0.4 if i > 36000 else 0.0)
		Breeze.turn(DT, Breeze.heading(when, 4242))
		Breeze.tell(DT, 0.9 if i % 9000 < 3000 else 0.3)
		var a := was.angle_to(Breeze.way)
		if absf(a) > Breeze.TURNS * DT * 1.01: err = "it jumped by %f" % a; break
		var step := (Breeze._run - ran + Vector2(1.5, 1.5)).posmod(1.0) - Vector2(0.5, 0.5)
		if step.length() > 0.0015 or step.dot(Breeze.way) <= 0.0: err = "the gusts jumped by %s" % step; break
		var c := CloudSky.drift(i * DT, 4242)
		if c.distance_to(clouds) > 0.2: err = "the clouds jumped by %f" % c.distance_to(clouds); break
		was = Breeze.way; ran = Breeze._run; clouds = c
		var off := wrapf(was.angle() - Breeze.WAY.angle(), -PI, PI)
		least = minf(least, off); most = maxf(most, off)
	if err == "" and most - least < 0.7: err = "a day, and it turned by no more than %.2f" % (most - least)
	if err == "" and Breeze.heading(5.3, 77) != Breeze.heading(5.3, 77): err = "not the same for the same hour"
	Breeze.way = way; Breeze.carried = carried; Breeze.wind = wind
	return err

func test_a_front_turns_it() -> String:
	var s := Storm.new({"stage": Storm.GATHER, "thunder": true, "timer": 60.0})
	if s.veer() != 0.0: return "it turns before the front is here"
	s.enter(Storm.LIGHT); s.enter(Storm.FULL)
	var before := s.veer()
	s.timer = 0.0
	var after := s.veer()
	s.enter(Storm.BREAK)
	if before > 0.01 or after < 1.4 or absf(s.veer() - after) > 0.01: return "%f, then %f, then %f" % [before, after, s.veer()]
	s.enter(Storm.CLEAR)
	if absf(s.veer() - after) > 0.01: return "it jumps back as the sky clears: %f" % s.veer()
	s.timer = 0.0
	return "" if s.veer() < 0.01 else "it never goes back"

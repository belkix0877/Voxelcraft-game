extends RefCounted
## Names and chat in a shared world (net/names.gd). The blocked words themselves never stand here in plain text: the
## tests take them out of the packed list and dress them up.

const List := preload("res://net/names_list.gd")

func _entries(kind: String) -> Array[String]:
	var out: Array[String] = []
	for line in Marshalls.base64_to_utf8("".join(List.PACKED)).split("\n", false):
		if line.begins_with(kind + " "): out.append(line.substr(2))
	return out

func _plain_words() -> Array[String]:
	var out: Array[String] = []
	var plain := RegEx.create_from_string("^[a-z]+$")
	for w in _entries("A") + _entries("W"):
		if plain.search(w) != null: out.append(w)
	return out

func _swap(w: String, from: String, to: String) -> String:
	for i in from.length(): w = w.replace(from[i], to[i])
	return w

# a failure says which entry, never the word
func _all_caught(words: Array[String], dress: Callable, how: String) -> String:
	var missed: Array[String] = []
	for w in words:
		var worn: String = dress.call(w)
		if not Names.clean(worn).contains("*") or Names.clean(worn) == worn: missed.append("%s…%d" % [w[0], w.length()])
		elif worn.length() <= Names.MOST and Names.why_not(worn, []) == "": missed.append("name %s…%d" % [w[0], w.length()])
	return "" if missed.is_empty() else "%s: %d let through (%s)" % [how, missed.size(), ", ".join(missed.slice(0, 12))]

func test_every_entry_is_caught_in_every_dress() -> String:
	var words := _plain_words()
	if words.size() < 150: return "only %d words in the list" % words.size()
	var long: Array[String] = []
	for w in words: if w.length() >= 4: long.append(w)
	var dresses := {
		"plain": func(w): return w,
		"capitals": func(w): return w.to_upper(),
		"held down": func(w): return w[0] + w[1] + w[1] + w[1] + w.substr(1),
		"full width": func(w):
			var o := ""
			for ch in w: o += char(ch.unicode_at(0) + 0xfee0)
			return o,
		"other alphabet": func(w): return w.replace("a", "а").replace("e", "е").replace("o", "о").replace("i", "і").replace("c", "с"),
		"accents": func(w): return w.replace("a", "ä").replace("e", "é").replace("i", "ï").replace("o", "ø").replace("u", "ü"),
		"loose accents": func(w): return w[0] + "\u0301" + w.substr(1),
		"hidden joiner": func(w): return w[0] + "\u200b" + w.substr(1),
		"small capitals": func(w): return _swap(w, "abcdeghiklmnoprtuvwyz", "ᴀʙᴄᴅᴇɢʜɪᴋʟᴍɴᴏᴘʀᴛᴜᴠᴡʏᴢ"),
		"upside down": func(w): return _swap(w, "acefghikmrtvwy", "ɐɔǝɟƃɥᴉʞɯɹʇʌʍʎ"),
		"ph": func(w): return w if w.contains("ff") else w.replace("f", "ph"),
		"between other words": func(w): return "oh " + w + "!",
		"with a number": func(w): return w + "7",
	}
	for how: String in dresses:
		var r := _all_caught(words, dresses[how], how)
		if r != "": return r
	for how: String in ["dots", "spaces", "digits", "a star"]:
		var r := _all_caught(long, {
			"dots": func(w): return ".".join(w.split("")),
			"spaces": func(w): return " ".join(w.split("")),
			"digits": func(w): return w[0] + w.substr(1, w.length() - 2).replace("o", "0").replace("i", "1").replace("e", "3") + w[-1],
			"a star": func(w): return w[0] + "*" + w.substr(2)}[how], how)
		if r != "": return r
	return ""

func test_phrases_and_glued_names() -> String:
	for p in _entries("P"):
		for worn: String in [p, p.replace(" ", ""), p.to_upper()]:
			if Names.clean(worn) == worn: return "a phrase of %d letters let through" % p.length()
	for w in _entries("W"):
		var glued := "Big" + w.capitalize().replace(" ", "") + "Fan"
		if glued.length() <= Names.MOST and Names.why_not(glued, []) == "": return "glued: %s…%d" % [w[0], w.length()]
	var spelt := _all_caught(_entries("M"), func(w): return "you " + w, "misspelt")
	if spelt == "": spelt = _all_caught(_entries("B"), func(w): return "xo" + w + "ox", "misspelt inside a word")
	if spelt != "": return spelt
	for n in _entries("N"):
		if Names.why_not("Sam" + n, []) == "": return "a number let through in a name"
		if Names.clean("I'm at " + n) != "I'm at " + n: return "a place on the map was starred out"
	return ""

func test_innocent_names() -> String:
	for n: String in ["Sam", "Joe", "John", "Alex", "Mike", "Ron", "Bob", "Cynthia", "Confucius", "Scunthorpe", "Essex Girl", "BassPlayer", "GrassHopper", "Class5",
			"Cassandra", "Therapist", "Grapevine", "Cockpit", "Peacock", "Hancock", "Dickens", "Titan", "Titania", "Analyst", "Canal Boat", "Assassin", "Passenger",
			"Rapper", "Saltwater", "Nightwatch", "Sussex", "Cucumber", "Document", "Shiitake", "Fuchsia", "Montenegro", "Snigger", "Player455", "Kilt Maker", "Hello",
			"Zoë", "José", "Łukasz", "Иван", "Мария", "小明子", "さくら", "김민준", "محمد", "नीरज", "Ωmega", "xX_Dragon_Xx", "O'Brien", "a.b", "123", "Anna1", "Anna5", "Pack1", "Lollipop"]:
		var why := Names.why_not(n, [])
		if why != "": return "%s: %s" % [n, why]
	return ""

func test_innocent_chat() -> String:
	for line: String in ["Hello everybody!", "push it over there", "pass hit points to me", "the pen is mine", "who're you?", "I shot a wolf", "as she said", "it was a class act",
			"I kicked it and clicked", "bring 455 iron and 5 5 5 coal", "a s d f", "I need a hoe, an axe & a pick", "damn, what the hell", "this is crap", "I'm at 1488, -30",
			"wait 10 s", "assess the damage", "let's go to Essex :)", "2 * 3 = 6", "**wow**", "¿Qué tal?", "привет, как дела?", "你好", "こんにちは", "👍 nice 🎣", "[b]x[/b]", "100%", "CCC", "love xxx", "lol!", "lol!!! lol1", "Anna!", "pack!", "loll", "a lollipop!", "sit down", "10 secs", "the FAQ", "silt and slit", "titles", "who seeks finds", "torpedo", "ashtray", "savage", "cappuccino", "dazzle", "circumference", "shenanigans"]:
		var got := Names.clean(line)
		if got != line: return "'%s' became '%s'" % [line, got]
	return ""

func test_what_the_game_calls_things_is_let_through() -> String:
	var n := 0
	var said := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://assets/data"): if f.ends_with(".json"): files.append("res://assets/data/" + f)
	for p: String in ["ui", "entities", "player", "world", "items"]:
		for f in DirAccess.get_files_at("res://" + p): if f.ends_with(".gd"): files.append("res://%s/%s" % [p, f])
	var seen := {}
	var bad: Array[String] = []
	for f in files:
		for m in said.search_all(FileAccess.get_file_as_string(f)):
			var text := m.get_string(1).replace("%s", "thing").replace("_", " ").replace("\\n", " ").replace("\\t", " ").strip_edges()
			if text.length() < 3 or text.length() > Names.LINE_MOST or seen.has(text) or text == text.to_upper() or text.contains("cock"): continue      # (crafting patterns; the hammer's working name)
			seen[text] = true
			n += 1
			var plain := Names.clean(text)
			if plain.count("*") != text.count("*"): bad.append("%s: '%s'" % [f.get_file(), text])
	if not bad.is_empty(): return "starred out: " + ", ".join(bad)
	return "" if n > 1500 else "only %d texts read" % n

func test_length_and_empty() -> String:
	for n: String in ["", "  ", "ab", " ab ", "...", "   ", "!!!", "\u200b\u200b\u200b", "\u3164\u3164\u3164", "a\u200bbc", "Sam\u202eeoJ", "Sam\nJoe", "a\u00a0\u00a0b", "x".repeat(25), "x".repeat(200000),
			"Z\u0301\u0302\u0303\u0304\u0305oe"]:
		if Names.why_not(n, []) == "": return "'%s' (%d) let through" % [n.left(20).c_escape(), n.length()]
	for n: String in ["abc", "ab".repeat(12), "  Sam  ", "\tSam\n"]:
		if Names.why_not(n, []) != "": return "'%s': %s" % [n.c_escape(), Names.why_not(n, [])]
	return ""

func test_no_two_alike() -> String:
	var taken := ["Mike", "Joe Blow", "Иван", "Sam1"]
	for n: String in ["Mike", "mike", " MIKE ", "M1ke", "Mіke", "Míke", "M_i_k_e", "MlKE", "joeblow", "Joe  Blow", "ИВАН", "SamI", "Saml"]:
		if Names.why_not(n, taken) == "": return "'%s' passes beside the ones already here" % n
	for n: String in ["Mika", "Mike2", "Joe", "Sam2", "Sam"]:
		if Names.why_not(n, taken) != "": return "'%s': %s" % [n, Names.why_not(n, taken)]
	return "" if Names.why_not("Sam", [null, 7, "", []]) == "" else "odd things in the list of taken names"

func test_nobody_speaks_as_the_game() -> String:
	for n: String in ["Admin", "ADMIN", "Adm1n", "Server", "S3rver", "system", "Highloam", "admin bob", "Moderator Joe", "[Host]"]:
		if Names.why_not(n, []) == "": return "'%s' let through" % n
	for n: String in ["Hostile", "Modern", "Badminton", "Owen"]:
		if Names.why_not(n, []) != "": return "'%s' refused" % n
	return ""

func test_a_chat_line_is_one_short_line() -> String:
	if Names.clean("  one\r\n\ttwo\u2028three  ") != "one two three": return "'%s'" % Names.clean("  one\r\n\ttwo\u2028three  ").c_escape()
	if Names.clean("\u0000\u0007\u202e\u200b \n") != "": return "nothing but hidden characters should leave nothing"
	if Names.clean("abc\u202edef\u2066g") != "abcdefg": return "marks that turn the writing round stayed in"
	if Names.clean("x".repeat(100000)).length() != 200: return "%d long" % Names.clean("x".repeat(100000)).length()
	if Names.clean("e" + "\u0301".repeat(50) + "!").length() != 4: return "a tower of accents stayed"
	return ""

func test_rubbish_does_no_harm_and_costs_little() -> String:
	var dice := RandomNumberGenerator.new()
	dice.seed = 9
	var worst := 0
	var letters := "kfuctihsan 1!*.@"
	for i in 400:
		var s := ""
		for k in dice.randi_range(0, 260):
			s += char(dice.randi_range(1, 0x2fff)) if i % 2 else letters[dice.randi() % letters.length()]
		var t := Time.get_ticks_usec()
		var line := Names.clean(s)
		Names.why_not(s.left(24), ["Sam", s.left(9)])
		worst = maxi(worst, Time.get_ticks_usec() - t)
		if line.length() > 200: return "%d long" % line.length()
		if line.contains("\n") or line.contains("\u202e"): return "a hidden character stayed in"
	for hard: String in ["f".repeat(200), "a* ".repeat(70), "s".repeat(199) + "!", "*".repeat(200), "f u ".repeat(50), "c".repeat(100) + "o".repeat(100)]:
		var t := Time.get_ticks_usec()
		Names.clean(hard)
		worst = maxi(worst, Time.get_ticks_usec() - t)
	print("names: the dearest line took %.1f ms" % (worst / 1000.0))
	return "" if worst < 60000 else "a line took %.1f ms" % (worst / 1000.0)

func test_the_filter_is_each_players_own() -> String:
	var rude := "you " + _entries("A")[0] + "\n!\u202e"
	var starred := Names.clean(rude)
	if Names.line_for(rude, false, false) != "you " + _entries("A")[0] + " !": return "both have it off, and it isn't left as typed (or not made safe to show)"
	for who in [[true, false], [false, true], [true, true]]:
		if Names.line_for(rude, who[0], who[1]) != starred or not starred.contains("*"): return "writer %s, reader %s: not starred" % who
	return "" if Settings.DEFAULTS.chat_filter == true else "the filter isn't on from the start"

func test_turning_the_filter_off_asks_first() -> String:
	var before: Variant = Settings.get_value("chat_filter")
	Settings.set_value("chat_filter", true)
	var asked := []
	var screen: Control = load("res://ui/settings_screen.gd").new()
	screen.confirm = func(text: String, ok: String, yes: Callable, danger := false, _no := Callable(), _keep := "") -> void: asked.append([text, ok, yes, danger])
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var sw: CheckButton = screen.find_child("chat_filter", true, false)
	var bad := ""
	if sw == null: bad = "no switch"
	else:
		sw.button_pressed = false
		if asked.size() != 1: bad = "asked %d times" % asked.size()
		elif Settings.get_value("chat_filter") != true or not sw.button_pressed: bad = "off before the answer"
		else:
			asked[0][2].call()
			if Settings.get_value("chat_filter") != false or sw.button_pressed: bad = "a yes doesn't turn it off"
			sw.button_pressed = true
			if bad == "" and (Settings.get_value("chat_filter") != true or asked.size() != 1): bad = "turning it on again should just do it"
	screen.free()
	Settings.set_value("chat_filter", before)
	return bad

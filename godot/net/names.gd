class_name Names
extends RefCounted
## What a player may be called in a shared world, and what of a chat line may be shown. The host calls both on whatever
## comes over the wire, so any text at all may come in: very long, hidden characters, line breaks, marks that turn the
## writing round. The blocked words are in names_list.gd, packed so nobody reads them by accident
## (tools/names_list.py opens and packs it). Its kinds:
##   A  blocked anywhere inside a word          W  blocked only as a word of its own
##   P  a phrase, spaces or not                 N  a number, blocked in names only (in chat it may be a place on the map)
##   M  a misspelling, blocked as a word of its own and only as it stands (it is too near to innocent words for more)
##   B  a misspelling, blocked as it stands anywhere inside a word
## Caught as well: look-alike letters (other alphabets, accents, small capitals, letters stood on their heads), numbers and
## signs for letters (0 for o, 3 for e, $ for s), ph for f, a letter held down, one letter starred out, letters spaced or
## dotted apart, hidden characters between them. The common misspellings, swapped letters and words written backwards
## stand in the list. Mild words (damn, hell, crap) are let through.

const LEAST := 3
const MOST := 24
const LINE_MOST := 200
const HIDDEN := -1               # a character that shows nothing, or that turns the writing round
const LETTER := "[a-z\u0080-\U10ffff]"

# the letters each plain one is mistaken for (small ones: the text is put in small letters first)
static var _looks := {
	"a": "àáâãäåāăąǎạảấầẩẫậắằẳẵặаαάɑᴀɐᵃ", "b": "ßвьβƀɓʙᵇ", "c": "çćĉċčсϲƈᴄɔᶜ", "d": "ďđԁɗðᴅᵈ", "e": "èéêëēĕėęěẹẻẽếềểễệеёεέєᴇǝəᵉ",
	"f": "ƒꜰɟᶠ", "g": "ĝğġģɡǵɢƃᵍ", "h": "ĥħнһʜɥʰ", "i": "ìíîïĩīĭįıịỉіїιίɩɪᴉⁱ", "j": "ĵјʝᴊʲ", "k": "ķĸкκƙᴋʞᵏ", "l": "ĺļľŀłӏʟˡ", "m": "мɱᴍɯᵐ",
	"n": "ñńņňŉŋηпήɴⁿ", "o": "òóôõöøōŏőơọỏốồổỗộớờởỡợоοόөᴏᵒ", "p": "рρþƥᴘᵖ", "q": "ԛ", "r": "ŕŗřɾгʀɹʳ", "s": "śŝşšșѕʂꜱˢ", "t": "ţťŧțтτᴛʇᵗ",
	"u": "ùúûüũūŭůűųưụủứừửữựυύμµцʋᴜᵘ", "v": "νѵᴠʌᵛ", "w": "ŵẁẃẅωώԝшᴡʍʷ", "x": "хχ×ˣ", "y": "ýÿŷỳỵỷỹуγўүʏʎʸ", "z": "źżžʐƶᴢᶻ"}
# what stands in for a letter in a blocked word
static var _stand_ins := {"a": "a4@", "b": "b8", "c": "ck", "e": "e3", "g": "g96", "i": "i1!|l", "k": "kc", "l": "l1!|i", "o": "o0", "s": "s5$z",
	"t": "t7+", "u": "uvy", "z": "zs"}
# words that are fine but hold a blocked one, or look like it
static var _fine := ["askance", "assess", "confuci", "cynthia", "fuchs", "fukuo", "fukuy", "kilt", "loll", "lollipop", "mishit", "niggard",
	"pen is", "pussycat", "pussyfoot", "rapped", "rapper", "rapping", "scunthorpe", "shiitake", "shitake", "snigger",
	"tilt", "tittle", "whitti", "whittl", "who re"]
# names that would pass for the game's own voice
static var _ours := ["admin", "administrator", "moderator", "mod", "developer", "dev", "server", "system", "host", "console", "staff", "support",
	"owner", "highloam", "voxelcraft", "you", "everyone", "nobody"]

static var _plain := {}          # look-alike -> plain letter, by code
static var _rules: Array[RegEx] = []
static var _numbers: RegEx = null
static var _innocent: RegEx = null

## "" if `name` may be used in a world where the names in `taken` are in use, else the sentence to show.
static func why_not(name: String, taken: Array) -> String:
	var want := name.left(1000).strip_edges()
	if want.length() < LEAST: return "A name needs at least %d characters." % LEAST
	if want.length() > MOST: return "A name can have at most %d characters." % MOST
	var seen := _read(want)
	if seen.hidden: return "That name has characters that don't show. Please type it again."
	if not _has_letter(seen.text): return "A name needs at least one letter or number."
	var bone := _bones(seen.text)
	for word: String in _ours:
		if bone == _bones(word): return "That name is kept for the game itself."
	for part: String in String(seen.text).split(" ", false):
		if part in ["admin", "administrator", "moderator"]: return "That name is kept for the game itself."
	if _numbers.search(seen.text) != null or not _found(seen.text).is_empty() or not _found(_split_capitals(want)).is_empty():
		return "That name can't be used here. Please pick another."
	for other in taken:
		if _bones(_read(str(other).left(1000).strip_edges()).text) == bone: return "Somebody here already has that name, or one that looks just like it."
	return ""

## The chat line as it goes to one reader. The filter is each player's own (Settings "chat_filter"): words are starred
## out if the writer or this reader has it on. The host calls it once for each reader.
static func line_for(line: String, writer_filters: bool, reader_filters: bool) -> String:
	return clean(line) if writer_filters or reader_filters else tidy(line)

## The chat line as it may be shown: one line, nothing hidden in it, blocked words starred out. "" if nothing is left.
static func clean(line: String) -> String:
	var kept := tidy(line)
	if kept == "": return ""
	var seen := _read(kept)
	for span: Vector2i in _found(seen.text):
		for i in range(span.x, span.y):
			var at: int = seen.at[i]
			if kept[at] != " ": kept[at] = "*"
	return kept

## One line, not too long, nothing hidden in it; the words are left alone. Never show a line that hasn't been through this.
static func tidy(line: String) -> String:
	var kept := ""
	var marks := 0
	var gap := true
	for ch in line.left(LINE_MOST * 5):
		var c := ch.unicode_at(0)
		if c <= 32 or c == 0x7f or c == 0x2028 or c == 0x2029 or _is_blank(c):
			if not gap: kept += " "
			gap = true
			continue
		if _is_hidden(c): continue
		marks = marks + 1 if _is_mark(c) else 0
		if marks > 2: continue
		kept += ch
		gap = false
	return kept.left(LINE_MOST).strip_edges()

# The text as the rules read it: small plain letters, digits and the signs that stand in for letters; everything else a
# space. `at` tells where in the original each character stood.
static func _read(s: String) -> Dictionary:
	_ready_rules()
	var small := s.to_lower()
	var text := ""
	var at := PackedInt32Array()
	var hidden := false
	var marks := 0
	for i in small.length():
		var c := _plain_code(small.unicode_at(i))
		if _is_mark(c):
			marks += 1
			if marks > 2: hidden = true
			continue
		marks = 0
		if c == HIDDEN:
			hidden = true
			continue
		text += char(c)
		at.append(i)
	return {"text": text, "at": at, "hidden": hidden}

static func _plain_code(c: int) -> int:
	if c >= 0xff01 and c <= 0xff5e: c = String(char(c - 0xfee0)).to_lower().unicode_at(0)      # full-width letters
	elif c >= 0x24b6 and c <= 0x24e9: c = 97 + (c - 0x24b6) % 26                               # letters in rings
	elif c >= 0x1d400 and c <= 0x1d6a3: c = 97 + (c - 0x1d400) % 26                            # mathematicians' letters
	elif c >= 0x1d7ce and c <= 0x1d7ff: c = 48 + (c - 0x1d7ce) % 10
	elif c >= 0x1f130 and c <= 0x1f189: c = 97 + mini((c - 0x1f130) % 32, 25)                  # letters in boxes
	if _plain.has(c): return _plain[c]
	if (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or char(c) in "!@$|+*#": return c
	if _is_mark(c): return c
	if _is_blank(c) or _is_hidden(c): return HIDDEN
	if c < 0xc0 or c == 0xd7 or c == 0xf7 or (c >= 0x2000 and c <= 0x2bff) or (c >= 0x3000 and c <= 0x303f) or c >= 0x1f000 and c < 0x20000: return 32
	return c

# control characters, marks that turn the writing round, joiners, private and broken codes
static func _is_hidden(c: int) -> bool:
	return c < 32 or (c >= 0x7f and c < 0xa0) or c == 0xad or c == 0x61c or c == 0x180e or (c >= 0x200b and c <= 0x200f) or (c >= 0x2028 and c <= 0x202e) \
		or (c >= 0x2060 and c <= 0x206f) or (c >= 0xd800 and c <= 0xf8ff) or c == 0xfeff or (c >= 0xfff0 and c <= 0xffff) or c >= 0xe0000

# looks like a space but isn't the ordinary one
static func _is_blank(c: int) -> bool:
	return c in [0xa0, 0x115f, 0x1160, 0x1680, 0x2800, 0x3000, 0x3164, 0xffa0, 0x202f, 0x205f] or (c >= 0x2000 and c <= 0x200a)

# accents that sit on the letter before
static func _is_mark(c: int) -> bool:
	return (c >= 0x300 and c <= 0x36f) or (c >= 0x483 and c <= 0x489) or (c >= 0x1ab0 and c <= 0x1aff) or (c >= 0x1dc0 and c <= 0x1dff) \
		or (c >= 0x20d0 and c <= 0x20ff) or (c >= 0xfe00 and c <= 0xfe0f) or (c >= 0xfe20 and c <= 0xfe2f)

static func _has_letter(text: String) -> bool:
	for ch in text:
		if not ch in " !@$|+*#": return true
	return false

# "BigOakTree" as its words, read like any other text
static func _split_capitals(s: String) -> String:
	var out := ""
	for i in s.length():
		if i > 0 and s[i] != s[i].to_lower() and s[i - 1] == s[i - 1].to_lower(): out += " "
		out += s[i]
	return _read(out).text

# what is left of a name when look-alikes are all one: two names with the same bones can't be told apart at a glance
static func _bones(text: String) -> String:
	var out := ""
	for ch in text:
		match ch:
			" ", "*", "#", "+": pass
			"0": out += "o"
			"1", "i", "!", "|": out += "l"
			"5", "$": out += "s"
			"@", "4": out += "a"
			"3": out += "e"
			_: out += ch
	return out.replace("rn", "m").replace("vv", "w")

# where blocked words stand in a text _read() has been over: from, to
static func _found(text: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for m in _innocent.search_all(text):
		for i in range(m.get_start(), m.get_end()): text[i] = "~"
	for rule in _rules:
		for m in rule.search_all(text):
			var letters := 0
			var signs := 0
			for ch in m.get_string():
				if (ch >= "a" and ch <= "z") or ch.unicode_at(0) > 0x7f: letters += 1
				elif ch != " ": signs += 1
			if letters >= maxi(signs, 1): out.append(Vector2i(m.get_start(), m.get_end()))
	return out

static func _ready_rules() -> void:
	if not _rules.is_empty(): return
	for plain: String in _looks:
		for ch: String in _looks[plain]: _plain[ch.unicode_at(0)] = plain.unicode_at(0)
	var anywhere := PackedStringArray()
	var alone := PackedStringArray()
	var apart := PackedStringArray()
	var numbers := PackedStringArray()
	var spelt := PackedStringArray()
	var within := PackedStringArray()
	for line in Marshalls.base64_to_utf8("".join(preload("res://net/names_list.gd").PACKED)).split("\n", false):
		var word := ""
		for ch in line.substr(2).to_lower(): word += char(_plain_code(ch.unicode_at(0)))
		match line[0]:
			"A":
				anywhere.append(_shape(word, ""))
				apart.append(_shape(word, " *"))
			"W":
				alone.append(_shape(word, ""))
				if word.length() > 2: apart.append(_shape(word, " +"))
			"M": spelt.append(word)
			"B": within.append(word)
			"P": alone.append(_shape(word, "").replace(" ", " *"))
			"N": numbers.append(word)
	var edges := "(?<!%s)(?:%%s)(?!%s)" % [LETTER, LETTER]
	_numbers = RegEx.create_from_string("(?<![0-9])(?:%s)(?![0-9])" % "|".join(numbers))
	_innocent = RegEx.create_from_string("|".join(_fine))
	_rules = [RegEx.create_from_string("|".join(anywhere)), RegEx.create_from_string(edges % "|".join(alone)), RegEx.create_from_string(edges % "|".join(apart)),
		RegEx.create_from_string(edges % "|".join(spelt)), RegEx.create_from_string("|".join(within))]

# The pattern for one blocked word: every letter or a stand-in for it, held down as long as you like. After the first
# letter a star will do too. One letter three times over takes no stand-ins, and
# at the end of a word a ! or a 1 is only that ("lol!", "Anna1").
static func _shape(word: String, between: String) -> String:
	var out := ""
	var i := 0
	while i < word.length():
		var ch := word[i]
		var run := 1
		while between == "" and i + run < word.length() and word[i + run] == ch: run += 1
		if ch == " ": out += " "
		else:
			var others: String = _stand_ins.get(ch, ch) if run < 3 else ch
			if i + run >= word.length():
				for sign: String in "1!|l5": if sign != ch: others = others.replace(sign, "")
			var one := "[%s%s]{%d,}" % [others, "*#" if i > 0 else "", run]
			out += "(?:%s|ph)" % one if ch == "f" and run == 1 else one
		i += run
		if i < word.length(): out += between
	return out

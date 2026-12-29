extends Control
## The end of a life: the world behind loses its colour and its focus (UIRoot's soft view), and at the left, in the title's
## type, what got you, where your things are, what would have helped, and where getting up again takes you. The rows come
## last and wake up after a second, so a click meant for the fight presses nothing. UIRoot shows it on "player_died" (the
## state is already DEAD).

signal respawn_pressed
signal title_pressed

const W := preload("res://ui/widgets.gd")
const MenuRow := preload("res://ui/menu_row.gd")
const ARM_DELAY := 1.0
const TEXT_W := 620.0           # long lines break to stay inside a small window

var content: VBoxContainer
var life_label: Label           # the world and its day
var cause_label: Label
var where_label: Label
var tip_label: Label
var respawn_button: MenuRow
var title_button: MenuRow
var _tween: Tween

func _init() -> void:
	name = "Death"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func _ready() -> void:
	content = W.vbox(6)
	content.name = "Column"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	content.offset_left = 56
	content.offset_right = 56 + TEXT_W
	content.offset_bottom = -36
	add_child(content)
	resized.connect(_fit)
	life_label = _line("Life", "BoneHint", 16)
	cause_label = _line("Cause", "TitleLabel", 40)
	content.add_child(W.spacer(2))
	where_label = _line("Where", "BoneLabel", 18)
	tip_label = _line("Tip", "BoneLabel", 16)
	tip_label.add_theme_color_override("font_color", Color("f2cf6b"))
	tip_label.visible = false
	content.add_child(W.spacer(16))
	respawn_button = MenuRow.new("Get back up", true)
	respawn_button.name = "GetUp"
	respawn_button.least = 420.0      # (room for where you wake up)
	respawn_button.pressed.connect(func() -> void: respawn_pressed.emit())
	content.add_child(respawn_button)
	content.add_child(W.spacer(6))
	title_button = MenuRow.new("Save and leave")
	title_button.name = "SaveLeave"
	title_button.pressed.connect(func() -> void: title_pressed.emit())
	content.add_child(title_button)
	_fit()

## narrower lines in a narrow window
func _fit() -> void:
	var w := clampf(size.x - 80.0, 240.0, TEXT_W)
	content.offset_right = 56 + w
	for l: Label in [life_label, cause_label, where_label, tip_label]:
		l.custom_minimum_size.x = w
	respawn_button.most = w

func _line(what: String, look: String, font_size: int) -> Label:
	var l := W.label("", look)
	l.name = what
	l.add_theme_font_size_override("font_size", font_size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = TEXT_W
	content.add_child(l)
	return l

## fills in the texts; at is where the player died (Vector3i, Vector3 or [x, y, z]) or null; echo: your death echo
## rose there and carries your things (EchoManager), so nothing was dropped; lost: they fell into the sky with you; empty: you had
## nothing on you; wake: where getting up takes you
func set_info(cause: String, at, kept: bool, echo := false, wake := "", lost := false, empty := false) -> void:
	var c := cause.strip_edges().trim_suffix(".")
	if c == "":
		c = "That was too much"
	cause_label.text = c[0].to_upper() + c.substr(1)
	var p := _pos_text(at)
	if kept:
		where_label.text = "You still have all your things."
	elif echo:
		where_label.text = "Your echo rose %s, carrying your things. Beat it to get them back." % ("at " + p if p != "" else "where you fell")
	elif empty:
		where_label.text = "You had nothing on you." + (" Your echo still has your things." if EchoManager.has_echo() else "")
	elif lost:
		where_label.text = "The sky kept your things. There's nothing left to go back for."
	else:
		where_label.text = "Your things lie %s. Your map marks the spot." % ("at " + p if p != "" else "where you fell")
	respawn_button.sub = wake

func set_life(text: String) -> void:
	life_label.text = text
	life_label.visible = text != ""

## what would have helped, after losing to a boss (its name is in the cause)
const TIPS := {
	"Barrow Knight": "Step back when the Knight's blade glows. Come in full armour, and eat first.",
	"Thornback": "Stand in front of something solid when the Thornback charges, then step aside.",
	"Cinder Tyrant": "When the Tyrant rises high above you, run: it's about to slam down. While its fire is dark, save your shots.",
	"Warden": "Bring a stack of blocks and build up as the water rises: standing dry, the Warden's light can't hurt you. Its water weakens your blows, so step aside when it lunges and hit it while it hangs there.",
	"Void Wyrm": "When the Wyrm roars it's coming down for you. Run to one side, not away from it. Braver: an arrow in its open mouth on the way down knocks it out of the sky.",
}
## and after a death by night before there's a bedroll: how to be done with the night
const NIGHT_TIP := "The night is theirs. Walls and a door keep them out until morning, and in a bedroll (3 wool, 3 planks) you sleep right through it."
const NIGHT_KILLERS := ["arrow", "zombie", "skeleton", "spider", "slime", "stalker"]
func set_tip(cause: String, first_nights := false) -> void:
	tip_label.text = ""
	for boss in TIPS:
		if cause.containsn(boss):
			tip_label.text = TIPS[boss]
	if tip_label.text == "" and first_nights and NIGHT_KILLERS.any(func(k: String) -> bool: return cause.containsn(k)):
		tip_label.text = NIGHT_TIP
	tip_label.visible = tip_label.text != ""

static func _pos_text(at) -> String:
	if at is Vector3i or at is Vector3:
		return "%d, %d, %d" % [floori(at.x), floori(at.y), floori(at.z)]
	if at is Array and (at as Array).size() >= 3:
		return "%d, %d, %d" % [floori(float(at[0])), floori(float(at[1])), floori(float(at[2]))]
	if at is Dictionary and at.has("x"):
		return "%d, %d, %d" % [floori(float(at.x)), floori(float(at.get("y", 0))), floori(float(at.get("z", 0)))]
	return ""

## the words come one after another, then the rows
func begin() -> void:
	set_buttons_enabled(false)
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	var t := 0.25
	for l: Label in [life_label, cause_label, where_label, tip_label]:
		l.modulate.a = 0.0
		_tween.tween_property(l, "modulate:a", 1.0, 0.45).set_delay(t).set_trans(Tween.TRANS_SINE)
		t += 0.18
	respawn_button.enter(ARM_DELAY - 0.15)
	title_button.enter(ARM_DELAY - 0.08)
	_tween.tween_callback(func() -> void: set_buttons_enabled(true)).set_delay(ARM_DELAY)

func set_buttons_enabled(on: bool) -> void:
	respawn_button.disabled = not on
	title_button.disabled = not on
	if on and is_visible_in_tree():
		respawn_button.grab_focus()

func buttons_enabled() -> bool:
	return not respawn_button.disabled

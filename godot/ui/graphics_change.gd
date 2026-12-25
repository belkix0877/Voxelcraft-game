class_name GraphicsChange
extends CanvasLayer
## "Applying graphics…": a moment for the settings that make the graphics driver build every shader again.
## Anti-aliasing, soft shadow edges, ambient occlusion, mirror water and sharpening each change how things are drawn, so
## on Vulkan and DirectX the next frame builds a new version of every shader in view. That frame took 5.3 s on the
## player's laptop, and looked like a crash. Godot 4.3 can't build them in the background, so the change waits two
## frames while this card appears, then it is applied, and ShaderWarmup draws everything once behind the card (or the
## next creature or portal would hitch in play). A combination already used in this world is applied at once.

const UI := preload("res://ui/widgets.gd")
enum Step { IDLE, SHOW, WARM }

const SHOW_FRAMES := 2      # the card has to reach the screen before the freeze
## the settings the card waits with; the others (volume, V-Sync, field of view, ...) always go straight through
const KEYS := ["shadows", "shadow_softness", "anti_aliasing", "ssao", "glow", "water_quality", "surfaces", "meadow", "light_shafts", "sharpen", "render_scale", "hidpi_3d", "texture_filter"]

var main: Node
## applied at once, without the card: headless runs draw nothing, and the benchmark waits for itself
var instant := DisplayServer.get_name() == "headless"
var _seen := {}             # combinations whose shaders this world has already built
var _queue: Array[String] = []
var _step := Step.IDLE
var _left := 0
var _warm: ShaderWarmup = null
var _cover: Control

func setup(m: Node) -> void:
	main = m
	name = "GraphicsChange"
	layer = 115                                # over the menus, under the playtest mark
	process_mode = Node.PROCESS_MODE_ALWAYS    # settings are changed with the game paused
	process_priority = 100
	_seen[combination()] = true                # what the loading screen is about to prepare
	_cover = Control.new()
	_cover.theme = UITheme.build()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP   # clicks made during the freeze land here, not on a button
	_cover.visible = false
	add_child(_cover)
	var card: PanelContainer = UI.panel("ModalPanel")
	var box: VBoxContainer = UI.vbox(6)
	box.add_child(UI.label("Applying graphics…", "HeadingLabel", HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UI.label("The first time can take a few seconds.", "HintLabel", HORIZONTAL_ALIGNMENT_CENTER))
	card.add_child(box)
	UI.center_in(_cover, card)

func busy() -> bool:
	return _step != Step.IDLE

## what the shaders are built for, from the settings as they are now
static func combination() -> String:
	var gl := Settings.opengl_srgb
	var v := [Settings.effective_aa(String(Settings.get_value("anti_aliasing")), gl), Settings.get_value("shadow_softness"),
		Settings.get_value("shadows") != "off", Settings.get_value("shadows") == "real"]
	for k in ["ssao", "water_quality", "surfaces", "meadow", "light_shafts", "sharpen"]:
		v.append(Settings.get_value(k))
	return "|".join(PackedStringArray(v.map(func(x): return str(x))))

## true when this change waits for the card (it is applied by itself a moment later)
func holds(key: String) -> bool:
	if not KEYS.has(key):
		return false
	if not busy():
		if instant or Settings.hold_saves or not (Game.state in [Game.State.PLAYING, Game.State.PAUSED]) or _seen.has(combination()):
			return false
		_cover.visible = true
		_step = Step.SHOW
		_left = SHOW_FRAMES
	if not _queue.has(key):
		_queue.append(key)
	return true

func _process(_dt: float) -> void:
	match _step:
		Step.SHOW:
			_left -= 1
			if _left < 0:
				_apply()
		Step.WARM:
			if _warm == null or not is_instance_valid(_warm) or _warm.is_queued_for_deletion():
				_warm = null
				if _queue.is_empty():
					_step = Step.IDLE
					_cover.visible = false
				else:
					_apply()        # changed again meanwhile

func _apply() -> void:
	var keys := _queue.duplicate()
	_queue.clear()
	for k in keys:
		main._apply_setting(k)
	_seen[combination()] = true
	_step = Step.WARM
	if main.player != null and bool(Settings.get_value("shader_warmup")):
		_warm = ShaderWarmup.start(main, main.player.camera, 0.1)   # small enough to stay hidden behind the card

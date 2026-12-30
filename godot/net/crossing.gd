class_name Crossing
extends RefCounted
## Everybody goes through a portal together: the game keeps one dimension open at a time. Somebody stands in it, the others hear of
## it, and when all of you are close by, it takes you. The host's game does the counting (docs/design/MULTIPLAYER-NEXT.md, A).

const NEAR := 6.0                    # blocks from whoever stands in it
const AGAIN := 10.0                  # seconds before the same thing is said again

var host: Host
var _stood := 0.0
var _told := ""
var _told_t := 0.0

func _init(h: Host) -> void:
	host = h

## the kind of portal somebody stands in, or 0
static func sheet_at(w: VoxelWorld, at: Vector3) -> int:
	for up: float in [0.2, 1.4]:
		var id := w.get_block(floori(at.x), floori(at.y + up), floori(at.z))
		if Dims.is_portal(id): return id
	return 0

func step(dt: float) -> void:
	var main: Node = host.main
	_told_t -= dt
	var by: Player = null
	var sheet := 0
	for who: Player in [main.player] + host.friends.values():
		if who is Friend and (who.dead or not who.position_known): continue
		sheet = sheet_at(main.world, who.position)
		if sheet != 0:
			by = who
			break
	if by == null:
		_stood = 0.0
		_told = ""
		return
	_stood += dt
	if _stood < Dimensions.PORTAL_TIME or main.dims.cooldown > 0.0: return
	var to := Dims.portal_target(sheet, main.dims.dim)
	var missing := missing_at(by.position)
	if missing.is_empty():
		_stood = 0.0
		_told = ""
		main.dims.travel(to, sheet)
		return
	var text := "%s is at the portal to %s. It takes you all, once everybody is there. Still missing: %s" % [by.called if by is Friend else host.called, Dims.display_name(to).replace("The ", "the "), ", ".join(missing)]
	if text == _told and _told_t > 0.0: return
	_told = text
	_told_t = AGAIN
	host.tell_all(text)
	host.say(text, "portal")

## who isn't here, or has something else open, or is down
func missing_at(at: Vector3) -> PackedStringArray:
	var out: PackedStringArray = []
	var main: Node = host.main
	if main.survival.dead or Game.state != Game.State.PLAYING or main.player.position.distance_to(at) > NEAR: out.append(host.called)
	for v: Host.Visitor in host.visitors.values():
		if v.in_world and (v.away > 0 or v.step == null or v.step.has(Wire.DOWN) or v.step.has(Wire.BUSY) or v.at.distance_to(at) > NEAR): out.append(v.called)
	return out

class_name Everybody
extends RefCounted
## Who is in this world, for whatever waits for somebody to come near (a Barrow's guards, the Warden, a named beast): you, and
## the friends who are here (Friend, a Player too). Alone it's only you.

var main: Node
var others: Array = []

func _init(m: Node) -> void:
	main = m

func all() -> Array: return [main.player] + others

func down(who: Player) -> bool:
	return who.dead if who is Friend else main.survival != null and main.survival.dead

func all_down() -> bool: return all().all(down)

## who is nearest to a place and on their feet; you, if nobody is
func nearest(at: Vector3) -> Player:
	var best: Player = main.player
	var d := INF
	if others.is_empty(): return best
	for who: Player in all():
		var far := at.distance_squared_to(who.position)
		if far < d and not down(who):
			d = far
			best = who
	return best

## says something to one of them, or to all within so many blocks of a place
func tell(who: Player, text: String) -> void:
	if not who is Friend: Events.emit_event("toast", {"text": text})
	elif who.tell.is_valid(): who.tell.call(Wire.TELL, {"text": text})

func tell_near(at: Vector3, far: float, text: String) -> void:
	for who: Player in all(): if who == main.player or who.position.distance_to(at) < far: tell(who, text)

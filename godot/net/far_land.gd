class_name FarLand
extends WorldSave
## The "save" of a friend's world: chunks the host has changed come over the wire and are read from here as if from a file. What
## a guest's game would write goes nowhere. Worker threads read while the main thread puts them in.

var things = null                     # the guest's own, as the host kept them (player.json)
var _here := {}                       # Vector2i -> bytes
var _mx := Mutex.new()

func put(p: Vector2i, packed: PackedByteArray) -> void:
	_mx.lock(); _here[p] = packed; _mx.unlock()

func has(p: Vector2i) -> bool:
	_mx.lock()
	var yes := _here.has(p)
	_mx.unlock()
	return yes

func forget(p: Vector2i) -> void:
	_mx.lock(); _here.erase(p); _mx.unlock()

func has_chunk(cx: int, cz: int) -> bool: return has(Vector2i(cx, cz))

func packed_chunk(cx: int, cz: int) -> PackedByteArray:
	_mx.lock()
	var b: PackedByteArray = _here.get(Vector2i(cx, cz), PackedByteArray())
	_mx.unlock()
	return b

func save_chunk(c: Chunk) -> bool:
	c.save_dirty = false
	return true

func save_json(_file: String, _data) -> void: pass
func load_json(file: String) -> Variant: return things if file == "player.json" else null

class_name Link
extends Node
## The line between two games: Godot's own (ENet) today, and Epic's relay in its place later (docs/design/MULTIPLAYER.md). It carries
## bytes, each message with its kind in front, and knows nothing about the game. Who says too much is cut off.

signal came(id: int)                                        # somebody is on the line (the host: a new one; a guest: the host)
signal gone(id: int)
signal got(id: int, kind: int, body: PackedByteArray)

const HOST := 1
const PORT := 24642
const SEATS := 4                     # with the host
const AT_THE_DOOR := 2               # so many more may knock, to be told why they can't come in
const GIVES_UP := 12.0               # seconds to reach the host

const CALM_BYTES := 400000.0         # a guest's share, bytes a second and messages a second, over some seconds
const CALM_COUNT := 400.0
const BURST := 5.0

var hosting := false
var on := false                      # the line is up
var why := ""                        # why it isn't
var _peer: ENetMultiplayerPeer
var _tried := 0.0
var _said := {}                      # id -> [bytes, messages] it still has to spend
var _news: Array = []                # [id, came or gone]: told when the line has done its round, for whoever hears it may close it
var _out := {}                       # id -> seconds until its line is cut (it hears what is on its way first)

func _init() -> void:
	name = "Link"
	process_mode = Node.PROCESS_MODE_ALWAYS

func open(port := PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, SEATS - 1 + AT_THE_DOOR)
	if err != OK:
		_peer = null
		return err
	hosting = true
	on = true
	_listen()
	return OK

func reach(address: String, port := PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		_peer = null
		return err
	_tried = 0.0
	_listen()
	return OK

func _listen() -> void:
	_peer.peer_connected.connect(func(id: int) -> void:
		_said[id] = [CALM_BYTES * BURST, CALM_COUNT * BURST]
		on = true
		_news.append([id, true]))
	_peer.peer_disconnected.connect(func(id: int) -> void:
		_out.erase(id)
		if _said.erase(id): _news.append([id, false]))

func others() -> Array:
	return _said.keys()

## sure: it arrives, and in the order it was sent; otherwise only the newest matters
func send(id: int, kind: int, body: PackedByteArray, sure := true) -> void:
	if _peer == null or not on or (hosting and not _said.has(id)): return
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return      # (they hung up a moment ago: `gone` follows)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sure else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE if kind == Wire.HEAR else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	# (a noise that comes after a newer position is still worth hearing)
	_peer.set_target_peer(id)
	var b := PackedByteArray([kind])
	b.append_array(body)
	_peer.put_packet(b)

## the line to that one is cut, once it has heard what was said to it
func drop(id: int, after := 1.0) -> void:
	if _said.has(id) and not _out.has(id): _out[id] = after

func leaving(id: int) -> bool: return _out.has(id)

func stop() -> void:
	if _peer == null: return
	_peer.close()
	_peer = null
	on = false
	_said.clear(); _out.clear()

## the last words are out and heard: waits (a moment, not longer) until the other side has hung up
func part(most_ms := 400) -> void:
	var t0 := Time.get_ticks_msec()
	while _peer != null and on and not _said.is_empty() and Time.get_ticks_msec() - t0 < most_ms:
		_peer.poll()
		while _peer.get_available_packet_count() > 0: _peer.get_packet()
		OS.delay_msec(4)
	stop()

func _tell() -> void:
	var all := _news
	_news = []
	for e: Array in all: (came if e[1] else gone).emit(e[0])

func _exit_tree() -> void:
	stop()

func _process(dt: float) -> void:
	if _peer == null: return
	if on and not hosting and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		stop()                           # (the host is gone, and that has been told)
		return
	_peer.poll()
	# (what they said before they went comes first)
	var went := _news.any(func(e: Array) -> bool: return not e[1])
	if not went: _tell()
	if _peer == null: return             # (somebody closed it, told by a signal just now)
	if not hosting and not on:
		_tried += dt
		if _tried > GIVES_UP or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			stop()
			gone.emit(HOST)
			return
	for id: int in _said:
		_said[id][0] = minf(_said[id][0] + CALM_BYTES * dt, CALM_BYTES * BURST)
		_said[id][1] = minf(_said[id][1] + CALM_COUNT * dt, CALM_COUNT * BURST)
	while _peer != null and _peer.get_available_packet_count() > 0:
		var id := _peer.get_packet_peer()
		var b := _peer.get_packet()
		if b.is_empty() or _out.has(id): continue
		if not _said.has(id):
			if not hosting and b.size() <= Wire.MOST_FROM_HOST and b[0] < Wire.KINDS: got.emit(id, int(b[0]), b.slice(1))
			continue
		if hosting:
			_said[id][0] -= b.size()
			_said[id][1] -= 1.0
			if b.size() > Wire.MOST_FROM_GUEST or _said[id][0] < 0.0 or _said[id][1] < 0.0:
				_out[id] = 0.0
				continue
		elif b.size() > Wire.MOST_FROM_HOST: continue
		if b[0] < Wire.KINDS: got.emit(id, int(b[0]), b.slice(1))
	for id: int in _out.keys():
		_out[id] -= dt
		if _out[id] <= 0.0 and _peer != null:
			_out.erase(id)
			_said.erase(id)
			_peer.disconnect_peer(id)
			gone.emit(id)
	if went: _tell()

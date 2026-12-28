extends Node
## Local network play over Wi-Fi or a phone hotspot. No internet and no server.
## ENet carries the match; small UDP packets find rooms. Must sit at the same
## node path on both phones.
const PORT := 24815
const DISCOVERY_PORT := 24816
const PROTOCOL := 1
const HELLO := "IC_FIND"

signal connected          # guest: reached the host
signal peer_joined        # host: a guest connected
signal peer_left          # either side: the other phone is gone
signal failed(reason: String)
signal received(message: Dictionary)
signal rooms_changed

var hosting := false
var active := false
var peer_id := 0          # the other phone
var room_name := "Room"
var rooms := {}           # ip -> {"name", "open", "seen"}
var lag := 0.0            # seconds of artificial delay, for tests only
var _udp: PacketPeerUDP
var _searching := false
var _next_probe := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func():
		peer_id = 1
		connected.emit())
	multiplayer.connection_failed.connect(func():
		close()
		failed.emit("Could not reach that room. Check that both phones are on the same Wi-Fi or hotspot."))
	multiplayer.server_disconnected.connect(func():
		peer_id = 0
		peer_left.emit())

func host(display_name: String) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	# Room for one guest plus a spare, so a guest can rejoin before the old link times out.
	var err := peer.create_server(PORT, 2)
	if err != OK:
		failed.emit("Cannot open a room: port %d is in use." % PORT)
		return err
	multiplayer.multiplayer_peer = peer
	hosting = true
	active = true
	room_name = display_name
	_udp = PacketPeerUDP.new()
	if _udp.bind(DISCOVERY_PORT) != OK:
		_udp = null    # manual IP joining still works
	else:
		_udp.set_broadcast_enabled(true)   # also takes Android's multicast lock
	return OK

func join(ip: String) -> Error:
	close()
	if not ip.strip_edges().is_valid_ip_address():
		failed.emit("That is not an IP address. It looks like 192.168.1.5")
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		failed.emit("Network error %d while joining." % err)
		return err
	multiplayer.multiplayer_peer = peer
	active = true
	return OK

func search() -> void:
	close()
	rooms = {}
	_udp = PacketPeerUDP.new()
	if _udp.bind(0) != OK:
		failed.emit("Cannot search for rooms. Type the host's IP address instead.")
		return
	_udp.set_broadcast_enabled(true)
	_searching = true
	_next_probe = 0.0

func close() -> void:
	if active and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _udp:
		_udp.close()
		_udp = null
	hosting = false
	active = false
	_searching = false
	peer_id = 0

## Addresses of this phone on local networks.
static func local_ips() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		if a.begins_with("192.168.") or a.begins_with("10."):
			return true
		var second := int(a.get_slice(".", 1))
		return a.begins_with("172.") and second >= 16 and second <= 31)

func send(message: Dictionary) -> void:
	if not active or peer_id == 0:
		return
	if lag > 0.0:
		get_tree().create_timer(lag).timeout.connect(func():
			if active and peer_id != 0:
				_recv.rpc_id(peer_id, message))
	else:
		_recv.rpc_id(peer_id, message)

@rpc("any_peer", "call_remote", "reliable")
func _recv(message: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() == peer_id:
		received.emit(message)

func _on_peer_connected(id: int) -> void:
	# Notice a dead link within a few seconds instead of half a minute.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(id):
		enet.get_peer(id).set_timeout(32, 3000, 7000)
	if not hosting:
		peer_id = 1
		return
	if peer_id != 0:
		# A second phone while one is playing: turn it away.
		enet.disconnect_peer(id)
		return
	peer_id = id
	peer_joined.emit()

func _on_peer_disconnected(id: int) -> void:
	if hosting and id == peer_id:
		peer_id = 0
		peer_left.emit()

func _process(delta: float) -> void:
	if _udp == null:
		return
	while _udp.get_available_packet_count() > 0:
		var text := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		if hosting and text == HELLO:
			_udp.set_dest_address(ip, port)
			_udp.put_packet(JSON.stringify({"v": PROTOCOL, "name": room_name, "open": peer_id == 0}).to_utf8_buffer())
		elif _searching:
			var info = JSON.parse_string(text)
			if info is Dictionary and info.get("v", 0) == PROTOCOL:
				rooms[ip] = {"name": str(info.name).left(24), "open": bool(info.open), "seen": Time.get_ticks_msec()}
				rooms_changed.emit()
	if not _searching:
		return
	for ip in rooms.keys():
		if Time.get_ticks_msec() - rooms[ip].seen > 4000:
			rooms.erase(ip)
			rooms_changed.emit()
	_next_probe -= delta
	if _next_probe > 0.0:
		return
	_next_probe = 1.0
	# Some hotspots drop the global broadcast, so also try each subnet's own.
	var targets := ["255.255.255.255"]
	for a in local_ips():
		var parts: PackedStringArray = a.split(".")
		parts[3] = "255"
		targets.append(".".join(parts))
	for target in targets:
		_udp.set_dest_address(target, DISCOVERY_PORT)
		_udp.put_packet(HELLO.to_utf8_buffer())

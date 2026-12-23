extends RefCounted

# LAN uses ENet and room codes use Epic P2P. Channel 0 carries reliable room changes
# and flip requests. Channel 1 carries replaceable, sequenced state.
signal changed
signal closed(reason: String)
signal received_frame(data: PackedFloat32Array)
signal flip(slot: int)
signal ultimate(slot: int)

const Garage = preload("res://garage.gd")
enum Action { CHOOSE, ULTIMATE }

enum Phase { OFF, CONNECTING, LOBBY, RACING }
enum Reject { CLOSED = 1, BAD_INVITE, FULL, STARTED }
const PORT := 27481
const VERSION := 4
const Arena = preload("res://arena.gd")
const MAX_DRIVERS := 3
const RELIABLE := ENetPacketPeer.FLAG_RELIABLE
const STALE_MS := 300
const CONNECT_MS := 9000

const Epic = preload("res://epic_room.gd")
var epic: Epic
var latency_ms := -1
var _sent_at := {}
var socket: ENetConnection
var server: ENetPacketPeer
var guests := {} # peer -> truck slot, assigned here, never by a guest
var phase := Phase.OFF
var hosting := false
var slot := 0
var roster := 1
var cars := [Garage.Car.OUTLAW,Garage.Car.OUTLAW,Garage.Car.BASTION]
var map_id := Arena.Map.DUSTWORKS
var round_id := 0
var invite := ""
var _pin := 0
var _deadline := 0
var sequence := 0
var ack := [0,0,0]
var drive := [Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var handbrake := [false,false,false]
var firing := [false,false,false]
var _last_input := [0,0,0]

static func network_label(ip: String) -> String:
	if not ip.is_valid_ip_address() or ":" in ip:
		return ""
	var octets := ip.split(".")
	if octets.size()!=4:
		return ""
	var a := int(octets[0])
	var b := int(octets[1])
	if a==100 and b>=64 and b<=127:
		return "VPN"
	if a==10 or (a==192 and b==168) or (a==172 and b>=16 and b<=31):
		return "LAN"
	if ip=="127.0.0.1":
		return "This Mac"
	return ""

func racing_now() -> bool:
	return phase==Phase.RACING

func open_epic(create: bool, code := ""):
	if phase!=Phase.OFF:
		return
	var attempt := Epic.new()
	epic = attempt
	hosting = create
	phase = Phase.CONNECTING
	_deadline = Time.get_ticks_msec()+40000
	changed.emit()
	var error := await attempt.open(create,code)
	if epic!=attempt:
		return
	if not error.is_empty():
		close(error)
		return
	invite = attempt.code.left(4)+"-"+attempt.code.right(4)
	if hosting:
		phase = Phase.LOBBY
		changed.emit()

func _send(dest, channel: int, bytes: PackedByteArray, flags: int):
	if epic:
		epic.send(dest,channel,bytes)
	else:
		dest.send(channel,bytes,flags)

func flush():
	if socket:
		socket.flush()

func host(ip: String):
	if phase!=Phase.OFF or network_label(ip).is_empty():
		return
	socket = ENetConnection.new()
	# Bind only to the address selected by the host.
	if socket.create_host_bound(ip,PORT,6,2)!=OK:
		socket = null
		closed.emit("Can't host here. Check the network or close other rooms.")
		return
	hosting = true
	_pin = Crypto.new().generate_random_bytes(4).decode_u32(0)%900000+100000
	invite = "%s/%d"%[ip,_pin]
	phase = Phase.LOBBY
	changed.emit()

func join(code: String):
	if phase!=Phase.OFF:
		return
	if not code.contains("/"):
		open_epic(false,code)
		return
	var parts := code.strip_edges().split("/")
	if parts.size()!=2 or network_label(parts[0]).is_empty() or parts[1].length()!=6 or not parts[1].is_valid_int():
		closed.emit("Paste the full invite, including the slash and six digits.")
		return
	socket = ENetConnection.new()
	if socket.create_host(1,2)==OK:
		server = socket.connect_to_host(parts[0],PORT,2,VERSION*1000000+int(parts[1]))
	if not server:
		socket = null
		closed.emit("Could not connect. Check your network and invite.")
		return
	_deadline = Time.get_ticks_msec()+CONNECT_MS
	phase = Phase.CONNECTING
	changed.emit()

func has_driver(index: int) -> bool:
	return (roster & (1<<index))!=0

func set_map(id: int):
	if hosting and phase==Phase.LOBBY and id>=0 and id<Arena.TITLES.size():
		map_id = id
		_sync_room()

func choose_car(id: int):
	if phase!=Phase.LOBBY or id<0 or id>=Garage.NAMES.size():
		return
	if hosting:
		cars[0] = id
		_sync_room()
	else:
		_request(Action.CHOOSE,id)

func request_ultimate():
	if phase==Phase.RACING:
		_request(Action.ULTIMATE)

func _request(action: Action, value := 0):
	if not hosting and (server or epic):
		_send(1 if epic else server,0,PackedInt32Array([round_id,action,value]).to_byte_array(),RELIABLE)
		flush()

func start():
	if hosting and phase==Phase.LOBBY and not guests.is_empty():
		round_id += 1
		phase = Phase.RACING
		_clear_input()
		_sync_room()

func lobby():
	if hosting and phase==Phase.RACING:
		phase = Phase.LOBBY
		_sync_room()

func _sync_room():
	for peer in guests:
		var data := PackedInt32Array([phase,guests[peer],roster,map_id,round_id,cars[0],cars[1],cars[2]])
		_send(peer,0,data.to_byte_array(),RELIABLE)
	flush()
	changed.emit()

func _accept(peer: ENetPacketPeer, token: int):
	if token!=VERSION*1000000+_pin:
		peer.peer_disconnect(Reject.BAD_INVITE)
	elif phase!=Phase.LOBBY:
		peer.peer_disconnect(Reject.STARTED)
	elif guests.size()>=MAX_DRIVERS-1:
		peer.peer_disconnect(Reject.FULL)
	else:
		_seat(peer)

func _seat(peer):
	var index := 2 if has_driver(1) else 1
	guests[peer] = index
	cars[index] = Garage.Car.OUTLAW
	roster |= 1<<index
	_sync_room()

func _clear_input():
	sequence = 0
	_sent_at.clear()
	latency_ms = -1
	ack.fill(0)
	drive.fill(Vector2.ZERO)
	firing.fill(false)
	handbrake.fill(false)
	_last_input.fill(0)

func send_controls(axes: Vector2, fire: bool, brake := false):
	if not hosting and (server or epic) and phase==Phase.RACING:
		sequence += 1
		_sent_at[sequence] = Time.get_ticks_msec()
		_sent_at.erase(sequence-180)
		_send(1 if epic else server,1,PackedFloat32Array([round_id,axes.x,axes.y,int(fire),sequence,int(brake)]).to_byte_array(),0)

func request_flip():
	if not hosting and (server or epic) and phase==Phase.RACING:
		_send(1 if epic else server,0,PackedInt32Array([round_id]).to_byte_array(),RELIABLE)

func send_frame(frame: PackedFloat32Array, final: bool):
	var packet := frame.to_byte_array()
	for peer in guests:
		# Order the result with the reliable start and lobby transitions.
		_send(peer,0 if final else 1,packet,RELIABLE if final else ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT)

func _controls(peer, channel: int, data: PackedByteArray):
	if not guests.has(peer):
		return
	var index: int = guests[peer]
	if channel==0 and data.size()==12 and data.decode_s32(0)==round_id:
		var action := data.decode_s32(4)
		var id := data.decode_s32(8)
		if phase==Phase.LOBBY and action==Action.CHOOSE and id>=0 and id<Garage.NAMES.size() and cars[index]!=id:
			cars[index] = id
			_sync_room()
		elif phase==Phase.RACING and action==Action.ULTIMATE:
			ultimate.emit(index)
		return
	if phase!=Phase.RACING:
		return
	if channel==0 and data.size()==4 and data.decode_s32(0)==round_id:
		flip.emit(index)
	elif channel==1 and data.size()==24:
		var input := data.to_float32_array()
		var axes := Vector2(input[1],input[2])
		if input[0]!=round_id or not axes.is_finite():
			return
		if not is_finite(input[4]) or input[4]<=ack[index] or input[4]>16777215:
			return
		ack[index] = int(input[4])
		drive[index] = axes.clampf(-1,1)
		firing[index] = input[3]==1
		handbrake[index] = input[5]==1
		_last_input[index] = Time.get_ticks_msec()

func _from_host(channel: int, data: PackedByteArray):
	if channel==0 and data.size()==32:
		var room := data.to_int32_array()
		if room[0] not in [Phase.LOBBY,Phase.RACING] or room[1] not in [1,2]:
			return
		if room[3]<0 or room[3]>=Arena.TITLES.size():
			return
		for i in MAX_DRIVERS:
			if room[5+i]<0 or room[5+i]>=Garage.NAMES.size():
				return
		for i in MAX_DRIVERS:
			cars[i] = room[5+i]
		if room[4]!=round_id:
			_clear_input()
		phase = room[0]
		slot = room[1]
		roster = room[2] & 7
		map_id = room[3]
		round_id = room[4]
		changed.emit()
	elif phase==Phase.RACING and data.size()%4==0 and data.size()<=4096 and data.size()>20:
		var frame := data.to_float32_array()
		if frame[0]==round_id:
			received_frame.emit(frame)

func _lost(peer, reason: int):
	if hosting:
		if guests.has(peer):
			var index: int = guests[peer]
			roster &= ~(1<<index)
			guests.erase(peer)
			_release_controls(index)
			_sync_room()
		return
	match reason:
		Reject.BAD_INVITE: close("Invite rejected. Check the code and game version.")
		Reject.FULL: close("All three slots are taken.")
		Reject.STARTED: close("Round in progress. Ask the host to return to the lobby.")
		Reject.CLOSED: close("The host closed the room.")
		_: close("Lost the host. Check the connection and join again.")

func measure(confirmed: int):
	if _sent_at.has(confirmed):
		var sample: int = Time.get_ticks_msec()-_sent_at[confirmed]
		latency_ms = sample if latency_ms<0 else roundi(lerpf(latency_ms,sample,.15))
		_sent_at.erase(confirmed)

func poll():
	if not socket and not epic:
		return
	var now := Time.get_ticks_msec()
	if phase==Phase.CONNECTING and now>_deadline:
		close("No reply. Check the invite and connection, then try again.")
		return
	if epic:
		epic.poll(self)
	else:
		_poll_lan()
	if hosting:
		for index in guests.values():
			if now-_last_input[index]>STALE_MS:
				_release_controls(index)

func _release_controls(index: int):
	drive[index] = Vector2.ZERO
	firing[index] = false
	handbrake[index] = false

func _poll_lan():
	for i in 64:
		var event := socket.service(0)
		var peer: ENetPacketPeer = event[1]
		match event[0]:
			ENetConnection.EVENT_NONE: break
			ENetConnection.EVENT_ERROR:
				close("Network error. Check the connection and try again.")
				return
			ENetConnection.EVENT_CONNECT:
				peer.set_timeout(16,2000,8000)
				if hosting:
					_accept(peer,event[2])
			ENetConnection.EVENT_DISCONNECT:
				_lost(peer,event[2])
				if not socket:
					return
			ENetConnection.EVENT_RECEIVE:
				var data := peer.get_packet()
				if hosting:
					_controls(peer,event[3],data)
				elif peer==server:
					_from_host(event[3],data)

func close(reason := ""):
	if epic:
		epic.close()
		epic = null
	if socket:
		for peer in socket.get_peers():
			peer.peer_disconnect_now(Reject.CLOSED)
		socket.destroy()
	socket = null
	server = null
	guests.clear()
	phase = Phase.OFF
	hosting = false
	slot = 0
	roster = 1
	round_id = 0
	invite = ""
	_clear_input()
	closed.emit(reason)

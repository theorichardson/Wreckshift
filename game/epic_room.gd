extends RefCounted

# Device ID authenticates a player with EOS Game Services. Use an untrusted
# game client here, never a server policy, account password or admin token.
const CONFIG := "res://eos_client.json"
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PREFIX := "WreckshiftV2"
const SIZE := 8
var lobby: HLobby
var peer: EOSGMultiplayerPeer
var code := ""
var host := false
var cancelled := false
var previously_connected := false
var pending := {}

static func credentials() -> HCredentials:
	if not FileAccess.file_exists(CONFIG):
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	if not data is Dictionary:
		return null
	var c := HCredentials.new()
	c.product_name = "Wreckshift"
	c.product_version = "0.11.1"
	for key in ["product_id","sandbox_id","deployment_id","client_id","client_secret"]:
		if not data.get(key) is String or data[key].strip_edges().is_empty():
			return null
		c.set(key,data[key].strip_edges())
	return c

static func normalize(text: String) -> String:
	var value := text.strip_edges().to_upper().replace("-","").replace(" ","")
	if value.length()!=SIZE:
		return ""
	for letter in value:
		if not ALPHABET.contains(letter):
			return ""
	return value

static func generate() -> String:
	var value := ""
	for byte in Crypto.new().generate_random_bytes(SIZE):
		value += ALPHABET[byte%ALPHABET.length()]
	return value

static func options(value: String) -> EOS.Lobby.CreateLobbyOptions:
	var opts := EOS.Lobby.CreateLobbyOptions.new()
	opts.lobby_id = PREFIX+value
	opts.bucket_id = PREFIX
	opts.permission_level = EOS.Lobby.LobbyPermissionLevel.InviteOnly
	opts.enable_join_by_id = true
	opts.disable_host_migration = true
	opts.max_lobby_members = 3
	return opts

func open(creating: bool, value: String) -> String:
	host = creating
	code = generate() if creating else normalize(value)
	if code.is_empty():
		return "Enter the eight characters from the host's room."
	var c := credentials()
	if not c:
		return "This build needs Epic configuration. LAN play is available."
	if not HPlatform.is_ready() and not await HPlatform.setup_eos_async(c):
		return "Could not start Epic Online Services. Check this build's configuration."
	if cancelled:
		return ""
	if not HAuth.is_logged_in() and not await HAuth.login_anonymous_async("Driver"):
		return "Epic guest login failed (%s). Check your connection."%EOS.result_str(HAuth.last_result)
	if cancelled:
		return ""
	var id := PREFIX+code
	if host:
		lobby = await HLobbies.create_lobby_async(options(code))
	else:
		lobby = await HLobbies.join_by_id_async(id)
	if not lobby:
		if host:
			return "Epic couldn't create the room (%s). Try again."%EOS.result_str(HLobbies.last_result)
		return "Can't join this room. Check the code, game version and available seats."
	if cancelled or lobby.lobby_id!=id:
		close()
		return "Epic returned an unexpected room ID."
	peer = EOSGMultiplayerPeer.new()
	# Only accept requests after the lobby service confirms membership.
	peer.set_auto_accept_connection_requests(false)
	var err := peer.create_server(id) if host else peer.create_client(id,lobby.owner_product_user_id)
	if err!=OK:
		return "Epic could not start the game connection (%s)."%error_string(err)
	return ""

func poll(session):
	if peer==null:
		return
	if not lobby.is_active() or peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED:
		session.close("The Epic room closed or lost its connection.")
		return
	if host:
		for user in peer.get_all_connection_requests():
			if session.racing_now() or session.guests.size()>=2:
				peer.deny_connection_request(user)
			elif lobby.get_member_by_product_user_id(user):
				peer.accept_connection_request(user)
				pending.erase(user)
			elif Time.get_ticks_msec()>pending.get(user,0) and pending.has(user):
				peer.deny_connection_request(user)
				pending.erase(user)
			elif not pending.has(user):
				pending[user] = Time.get_ticks_msec()+4000
	peer.poll()
	var connected := peer.get_all_peers()
	if host:
		for id in session.guests.keys():
			if not connected.has(id):
				session._lost(id,0)
		for id in connected:
			if not lobby.get_member_by_product_user_id(connected[id]):
				peer.disconnect_peer(id)
			elif not session.guests.has(id):
				if session.racing_now() or session.guests.size()>=2:
					peer.disconnect_peer(id)
				else:
					session._seat(id)
	elif connected.has(1):
		previously_connected = true
	elif previously_connected:
		session.close("Lost the host. Ask for a new room code.")
		return
	for i in mini(peer.get_available_packet_count(),128):
		var sender := peer.get_packet_peer()
		var channel := peer.get_packet_channel()
		var data := peer.get_packet()
		if host:
			session._controls(sender,channel,data)
		elif sender==1:
			session._from_host(channel,data)

func send(id: int, channel: int, packet: PackedByteArray):
	if peer==null or not peer.has_peer(id):
		return
	peer.set_target_peer(id)
	peer.transfer_channel = channel
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if channel==0 else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	peer.put_packet(packet)

func close():
	cancelled = true
	if peer:
		peer.close()
		peer = null
	if lobby and lobby.is_active():
		if host:
			lobby.destroy_async()
		else:
			lobby.leave_async()
	lobby = null

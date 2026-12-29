extends Node
## One explicit LAN guest. Raw ENet packets carry bounded JSON data, not RPC
## method names, objects or scripts. The host alone executes game actions.
## This does not discover public servers, open router ports or authenticate users.

signal connection_changed(connected: bool, status: String)
signal guest_ready_changed(ready: bool, epoch: int)
signal guest_command_received(command: Dictionary, sequence: int)
signal snapshot_received(snapshot: Dictionary)
signal command_ack(sequence: int, accepted: bool, message: String)

const DEFAULT_PORT := 26840
const PROTOCOL := 1
const SERVER_ID := 1
const MAX_CLIENT_PACKET := 2048
const MAX_SNAPSHOT_PACKET := 65536
const MAX_PACKETS_PER_POLL := 64
const MAX_SEQ := 1000000000
const ACK_HISTORY := 128
const HANDSHAKE_TIMEOUT := 10000
const HEARTBEAT_INTERVAL := 2000
const HEARTBEAT_TIMEOUT := 15000
const MAX_COMMANDS_PER_SECOND := 22
const TOWER_IDS := ["mg_nest","mortar","aa_gun","at_gun","radar_tower","tesla","sniper"]
const ABILITY_IDS := ["airstrike","artillery","emp_flare"]
const NAMED_SLOTS := ["bridge","mill","ford","hill","depot","gate","pier","hangar","beacon","crane","dock","fort"]

var mode := "offline"
var connected := false
var status := "Нет соединения"
var port := DEFAULT_PORT
var guest_id := 0
var session := ""
var last_snapshot: Dictionary = {}
var guest_ready := false
var peer: ENetMultiplayerPeer

var _started_at := 0
var _last_packet_at := 0
var _heartbeat_at := 0
var _hello_sent := false
var _send_sequence := 0
var _last_sequence := 0
var _pending_sequence := 0
var _last_ack := 0
var _revision := 0
var _received_revision := 0
var _ack_cache: Dictionary = {}
var _command_window_at := 0
var _commands_in_window := 0
var _peer_events: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)

func _exit_tree() -> void:
	_close_peer(true)

func _announce(is_connected: bool, text: String) -> void:
	connected = is_connected
	status = text
	connection_changed.emit(connected,status)

func _reset_session() -> void:
	session = ""
	guest_ready = false
	_hello_sent = false
	_send_sequence = 0
	_last_sequence = 0
	_pending_sequence = 0
	_last_ack = 0
	_revision = 0
	_received_revision = 0
	_ack_cache.clear()
	_command_window_at = 0
	_commands_in_window = 0
	last_snapshot.clear()
	_last_packet_at = Time.get_ticks_msec()
	_heartbeat_at = _last_packet_at

func _close_peer(notify_remote: bool) -> void:
	if peer:
		if notify_remote and connected and not session.is_empty():
			_send({"p":PROTOCOL,"type":"bye","session":session},guest_id if mode == "host" else SERVER_ID)
			var transport: ENetConnection = peer.get_host()
			if transport:
				transport.flush()
		peer.close()
		peer = null
	_peer_events.clear()
	mode = "offline"
	guest_id = 0
	connected = false
	_reset_session()

func stop() -> void:
	_close_peer(true)
	_announce(false,"Нет соединения")

func start_host(listen_port := DEFAULT_PORT, bind_address := "*") -> Error:
	_close_peer(true)
	if listen_port < 1 or listen_port > 65535 or (bind_address != "*" and not bind_address.is_valid_ip_address()):
		_announce(false,"Неверный адрес или UDP-порт")
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	var error := peer.create_server(listen_port,1)
	if error != OK:
		_close_peer(false)
		_announce(false,"Не удалось открыть UDP-порт %d: %s" % [listen_port,error_string(error)])
		return error
	mode = "host"
	port = listen_port
	_started_at = Time.get_ticks_msec()
	peer.peer_connected.connect(func(id: int) -> void: _peer_events.append([true,id]))
	peer.peer_disconnected.connect(func(id: int) -> void: _peer_events.append([false,id]))
	_announce(false,"Жду второго игрока · UDP %d" % port)
	return OK

func join_host(address: String, host_port := DEFAULT_PORT) -> Error:
	_close_peer(true)
	var clean := address.strip_edges()
	if host_port < 1 or host_port > 65535 or clean.is_empty() or clean.length() > 253 or clean.contains("/") or clean.contains(" ") or clean.contains("\\") or clean.contains("@"):
		_announce(false,"Неверный адрес или UDP-порт")
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	var error := peer.create_client(clean,host_port)
	if error != OK:
		_close_peer(false)
		_announce(false,"Не удалось подключиться: "+error_string(error))
		return error
	mode = "client"
	port = host_port
	_started_at = Time.get_ticks_msec()
	peer.peer_disconnected.connect(func(id: int) -> void: _peer_events.append([false,id]))
	_announce(false,"Подключаюсь к %s:%d…" % [clean,port])
	return OK

func _peer_connected(id: int) -> void:
	if mode != "host":
		return
	if guest_id != 0 and guest_id != id:
		peer.disconnect_peer(id,true)
		return
	guest_id = id
	_reset_session()
	_started_at = Time.get_ticks_msec()
	_announce(false,"Проверяю версию второго игрока…")

func _peer_disconnected(id: int) -> void:
	if mode == "host" and id == guest_id:
		_guest_left("Игрок 2 отключился · жду подключения")
	elif mode == "client" and id == SERVER_ID:
		_close_peer(false)
		_announce(false,"Хост отключился")

func _guest_left(text: String) -> void:
	guest_id = 0
	_reset_session()
	_announce(false,text)
	guest_ready_changed.emit(false,-1)

func _new_session_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func _integer(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and number >= low and number <= high and number == floorf(number)

static func canonical_command(command: Variant) -> bool:
	if not command is Dictionary or command.size() != 2 or not command.get("slot") is String or not command.get("action_key") is String:
		return false
	var slot: String = command.slot
	var action: String = command.action_key
	var is_grid := slot.length() == 2 and slot.unicode_at(0) >= 97 and slot.unicode_at(0) <= 108 and slot.unicode_at(1) >= 49 and slot.unicode_at(1) <= 55
	if slot not in NAMED_SLOTS and not is_grid:
		return false
	if action in ["select","upgrade","repair","skill","branch:power","branch:speed"]:
		return true
	if action.begins_with("build:"):
		return action.trim_prefix("build:") in TOWER_IDS
	if action.begins_with("ability:"):
		return action.trim_prefix("ability:") in ABILITY_IDS
	return false

func _send(packet: Dictionary, recipient: int) -> bool:
	if not peer or recipient <= 0 or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	var bytes := JSON.stringify(packet).to_utf8_buffer()
	if bytes.size() > MAX_SNAPSHOT_PACKET:
		return false
	peer.set_target_peer(recipient)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	peer.transfer_channel = 0
	return peer.put_packet(bytes) == OK

func send_command(command: Dictionary) -> int:
	if mode != "client" or not connected or not canonical_command(command) or _send_sequence >= MAX_SEQ:
		return -1
	var sequence := _send_sequence+1
	if not _send({"p":PROTOCOL,"type":"command","session":session,"seq":sequence,"command":command},SERVER_ID):
		return -1
	_send_sequence = sequence
	return sequence

func set_ready(value: bool, epoch := -1) -> bool:
	if mode != "client" or not connected:
		return false
	if epoch < 0:
		epoch = int(last_snapshot.get("plan_epoch",-1))
	if not _integer(epoch,0,MAX_SEQ):
		return false
	return _send({"p":PROTOCOL,"type":"ready","session":session,"value":value,"epoch":epoch},SERVER_ID)

func acknowledge(sequence: int, accepted: bool, message: String) -> bool:
	# Only the host's synchronous game callback may answer the in-flight
	# sequence; neither a client nor a late asynchronous callback can do so.
	if mode != "host" or not connected or sequence != _pending_sequence or sequence <= 0:
		return false
	var packet := {"p":PROTOCOL,"type":"ack","session":session,"seq":sequence,"ok":accepted,"message":message.left(240)}
	_ack_cache[sequence] = packet
	while _ack_cache.size() > ACK_HISTORY:
		_ack_cache.erase(_ack_cache.keys()[0])
	_pending_sequence = 0
	return _send(packet,guest_id)

func publish_snapshot(state: Dictionary) -> bool:
	if mode != "host" or not connected or _revision >= MAX_SEQ:
		return false
	if not _send({"p":PROTOCOL,"type":"snapshot","session":session,"revision":_revision+1,"state":state},guest_id):
		return false
	_revision += 1
	return true

func _process(_delta: float) -> void:
	if not peer:
		return
	peer.poll()
	# ENet may emit its signals from inside poll(); closing or modifying the
	# transport re-entrantly there can crash the engine. Defer our lifecycle
	# callbacks until polling has returned, before reading queued packets.
	var events := _peer_events.duplicate()
	_peer_events.clear()
	for event: Array in events:
		if not peer:
			break
		if event[0]:
			_peer_connected(event[1])
		else:
			_peer_disconnected(event[1])
	if not peer:
		return
	var now := Time.get_ticks_msec()
	var state := peer.get_connection_status()
	if mode == "client":
		if state == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_close_peer(false)
			_announce(false,"Соединение с хостом потеряно")
			return
		if state == MultiplayerPeer.CONNECTION_CONNECTED and not _hello_sent:
			_hello_sent = _send({"p":PROTOCOL,"type":"hello"},SERVER_ID)
	for _i: int in MAX_PACKETS_PER_POLL:
		if not peer or peer.get_available_packet_count() <= 0:
			break
		var sender := peer.get_packet_peer()
		var bytes := peer.get_packet()
		if bytes.is_empty() or bytes.size() > (MAX_CLIENT_PACKET if mode == "host" else MAX_SNAPSHOT_PACKET):
			continue
		var decoded := JSON.new()
		if decoded.parse(bytes.get_string_from_utf8()) == OK and decoded.data is Dictionary:
			_receive(sender,decoded.data)
	if not peer:
		return
	if not connected:
		if mode == "client" and now-_started_at > HANDSHAKE_TIMEOUT:
			_close_peer(false)
			_announce(false,"Хост не отвечает или версия несовместима")
		elif mode == "host" and guest_id != 0 and now-_started_at > HANDSHAKE_TIMEOUT:
			peer.disconnect_peer(guest_id,true)
			_guest_left("Подключение не подтверждено · жду игрока 2")
		return
	if now-_last_packet_at > HEARTBEAT_TIMEOUT:
		if mode == "host":
			peer.disconnect_peer(guest_id,true)
			_guest_left("Связь с игроком 2 потеряна · жду нового подключения")
		else:
			_close_peer(false)
			_announce(false,"Связь с хостом потеряна")
		return
	if now-_heartbeat_at > HEARTBEAT_INTERVAL:
		_heartbeat_at = now
		_send({"p":PROTOCOL,"type":"ping","session":session},guest_id if mode == "host" else SERVER_ID)

func _receive(sender: int, packet: Dictionary) -> void:
	if not _integer(packet.get("p"),1,MAX_SEQ) or not packet.get("type") is String:
		return
	var kind: String = packet.type
	if mode == "host":
		if sender != guest_id or guest_id == 0:
			return
		if kind == "hello" and not connected:
			if packet.size() != 2 or int(packet.p) != PROTOCOL:
				peer.disconnect_peer(guest_id,true)
				_guest_left("Несовместимая версия второго игрока")
				return
			session = _new_session_id()
			if _send({"p":PROTOCOL,"type":"welcome","session":session},guest_id):
				_last_packet_at = Time.get_ticks_msec()
				_announce(true,"Игрок 2 подключён")
			return
	elif mode == "client":
		if sender != SERVER_ID:
			return
		if kind == "welcome" and not connected and _hello_sent:
			if packet.size() == 3 and int(packet.p) == PROTOCOL and packet.get("session") is String and packet.session.length() == 32:
				session = packet.session
				_last_packet_at = Time.get_ticks_msec()
				_announce(true,"Вы подключены как игрок 2")
			return
	else:
		return
	if not connected or int(packet.p) != PROTOCOL or packet.get("session") != session:
		return
	_last_packet_at = Time.get_ticks_msec()
	if kind == "ping":
		return
	if kind == "bye":
		if mode == "host":
			peer.disconnect_peer(guest_id,true)
			_guest_left("Игрок 2 вышел · жду подключения")
		else:
			_close_peer(false)
			_announce(false,"Хост завершил соединение")
		return
	if mode == "host":
		match kind:
			"command":
				_receive_command(packet)
			"ready":
				if packet.size() == 5 and packet.get("value") is bool and _integer(packet.get("epoch"),0,MAX_SEQ):
					guest_ready = packet.value
					guest_ready_changed.emit(guest_ready,int(packet.epoch))
	else:
		match kind:
			"ack":
				if packet.size() == 6 and _integer(packet.get("seq"),1,_send_sequence) and packet.get("ok") is bool and packet.get("message") is String:
					var sequence := int(packet.seq)
					if sequence > _last_ack:
						_last_ack = sequence
						command_ack.emit(sequence,packet.ok,packet.message.left(240))
			"snapshot":
				if packet.size() == 5 and _integer(packet.get("revision"),1,MAX_SEQ) and int(packet.revision) > _received_revision and packet.get("state") is Dictionary:
					_received_revision = int(packet.revision)
					last_snapshot = packet.state.duplicate(true)
					snapshot_received.emit(last_snapshot.duplicate(true))

func _receive_command(packet: Dictionary) -> void:
	if not _integer(packet.get("seq"),1,MAX_SEQ):
		return
	var sequence := int(packet.seq)
	if sequence <= _last_sequence:
		# Replay the original response, never the action. Very old sequences
		# are refused even after their cached response has aged out.
		_send(_ack_cache.get(sequence,{"p":PROTOCOL,"type":"ack","session":session,"seq":sequence,"ok":false,"message":"Повторный приказ не выполняется"}),guest_id)
		return
	if sequence != _last_sequence+1:
		_send({"p":PROTOCOL,"type":"ack","session":session,"seq":sequence,"ok":false,"message":"Неверный номер приказа"},guest_id)
		return
	_last_sequence = sequence
	_pending_sequence = sequence
	if packet.size() != 5 or not canonical_command(packet.get("command")):
		acknowledge(sequence,false,"Неизвестный приказ")
		return
	var now := Time.get_ticks_msec()
	if now-_command_window_at >= 1000:
		_command_window_at = now
		_commands_in_window = 0
	_commands_in_window += 1
	if _commands_in_window > MAX_COMMANDS_PER_SECOND:
		acknowledge(sequence,false,"Слишком много приказов подряд")
		return
	guest_command_received.emit(packet.command.duplicate(),sequence)
	if _pending_sequence == sequence:
		acknowledge(sequence,false,"Хост не обработал приказ")

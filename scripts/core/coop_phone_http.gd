extends Node
## Opt-in phone controller on a single explicitly selected private IPv4.
## Small bounded HTTP/1.1 endpoint; no files, directory traversal, TLS, CORS,
## third-party resources, browser installation or external services.
signal connection_changed(value: bool, detail: String)
const DEFAULT_PORT := 26841
const PAGE := preload("res://scripts/core/coop_phone_page.gd")
const Network := preload("coop_network.gd")
const MAX_HEADER := 8192
const MAX_BODY := 2048
const MAX_RESPONSE := 131072
const MAX_CLIENTS := 12
const REQUEST_TIMEOUT := 3000
const IDLE_TIMEOUT := 9000
const MAX_SEQUENCE := 1000000000
var game: Node
var server := TCPServer.new()
var clients: Array[Dictionary] = []
var running := false
var connected := false
var address := ""
var port := DEFAULT_PORT
var pin := ""
var token := ""
var idle_at := 0
var last_sequence := 0
var last_payload := ""
var last_ack := {}
var pair_attempts := 0
var pair_window := 0
var orders := 0
var order_window := 0

static func private_ipv4(value: String) -> bool:
	var octets := value.split(".")
	if octets.size()!=4 or not value.is_valid_ip_address():
		return false
	for octet: String in octets:
		if not octet.is_valid_int() or str(int(octet))!=octet or int(octet)<0 or int(octet)>255:
			return false
	var a := int(octets[0])
	var b := int(octets[1])
	return value=="127.0.0.1" or a==10 or (a==172 and b>=16 and b<=31) or (a==192 and b==168) or (a==169 and b==254)

static func local_addresses() -> Array[String]:
	var options: Array[String] = []
	for value: String in IP.get_local_addresses():
		if private_ipv4(value) and value!="127.0.0.1" and value not in options:
			options.append(value)
	options.sort()
	return options

func bind(owner: Node) -> void:
	game = owner

func _duel_active() -> bool:
	return is_instance_valid(game) and "local_duel" in game and game.local_duel.active

func _match_active() -> bool:
	return is_instance_valid(game) and not game.in_menu and (_duel_active() or game.coop.active)

func _plan_epoch() -> int:
	return int(game.local_duel.plan_epoch if _duel_active() else game.coop.plan_epoch)

func _apply_order(intent: Dictionary) -> Dictionary:
	# The authenticated browser controls the P2 adapter chosen by the host;
	# it cannot choose or address a different player or board.
	if _duel_active():
		return game.local_duel.apply_remote(game,intent)
	return game.coop.apply_remote(game,intent)

func _set_ready(value: bool, epoch: int) -> bool:
	if _duel_active():
		return game.local_duel_set_network_ready(value,epoch)
	return game.coop_set_network_ready(value,epoch)

func new_pin() -> void:
	var previous := pin
	var fresh := Crypto.new().generate_random_bytes(4)
	pin = "%08d" % (fresh.decode_u32(0)%100000000)
	if pin==previous:
		# Ensure the host can distinguish PIN rotation without leaking the old PIN.
		new_pin()
		return
	pair_attempts = 0
	pair_window = Time.get_ticks_msec()

# P1 can deliberately revoke a forgotten browser session without ending
# the match. The host UI only offers this after the phone disconnects.
func reset_pairing() -> bool:
	if not running or connected:
		return false
	token = ""
	last_sequence = 0
	last_payload = ""
	last_ack.clear()
	new_pin()
	return true

func url() -> String:
	return "http://%s:%d/" % [address,port]

func start_host(requested_port := DEFAULT_PORT, listen_address := "") -> Error:
	if requested_port<1024 or requested_port>65535 or not private_ipv4(listen_address):
		return ERR_INVALID_PARAMETER
	if listen_address!="127.0.0.1" and listen_address not in local_addresses():
		return ERR_INVALID_PARAMETER
	stop()
	var err := server.listen(requested_port,listen_address)
	if err != OK:
		return err
	address = listen_address
	port = requested_port
	new_pin()
	running = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	return OK

func stop() -> void:
	running = false
	server.stop()
	for client: Dictionary in clients:
		client.peer.disconnect_from_host()
	clients.clear()
	token = ""
	last_ack.clear()
	last_payload = ""
	last_sequence = 0
	pin = ""
	_set_connected(false)
	set_process(false)

func _exit_tree() -> void:
	stop()

func _set_connected(value: bool) -> void:
	if connected==value:
		return
	connected = value
	connection_changed.emit(value,"Телефон P2 подключён" if value else "Телефон P2 отключился")

func _process(_dt: float) -> void:
	if not running:
		return
	var now := Time.get_ticks_msec()
	if connected and now-idle_at>IDLE_TIMEOUT:
		_set_connected(false)
	for i: int in 4:
		if not server.is_connection_available():
			break
		var peer := server.take_connection()
		if not peer:
			break
		if clients.size()>=MAX_CLIENTS:
			peer.disconnect_from_host()
			continue
		peer.set_no_delay(true)
		clients.append({"peer":peer,"data":PackedByteArray(),"reply":PackedByteArray(),"sent":0,"start":now})
	for i: int in range(clients.size()-1,-1,-1):
		var client: Dictionary = clients[i]
		var peer: StreamPeerTCP = client.peer
		peer.poll()
		if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED or now-int(client.start)>REQUEST_TIMEOUT:
			peer.disconnect_from_host()
			clients.remove_at(i)
			continue
		if not client.reply.is_empty():
			var sent: int = int(client.sent)
			var chunk: PackedByteArray = client.reply.slice(sent,mini(sent+16384,client.reply.size()))
			var writing := peer.put_partial_data(chunk)
			if writing[0]!=OK:
				peer.disconnect_from_host()
				clients.remove_at(i)
				continue
			client.sent = sent+int(writing[1])
			if client.sent>=client.reply.size():
				peer.disconnect_from_host()
				clients.remove_at(i)
			continue
		var count := peer.get_available_bytes()
		if count<=0:
			continue
		if count + client.data.size() > MAX_HEADER+MAX_BODY+4:
			client.reply = _json(413,{"error":"Слишком большой запрос"})
			continue
		var chunk := peer.get_data(count)
		if chunk[0]!=OK:
			peer.disconnect_from_host()
			clients.remove_at(i)
			continue
		client.data.append_array(chunk[1])
		client.reply = _request(client.data)

func _response(code: int, content_type: String, body: String) -> PackedByteArray:
	var content := body.to_utf8_buffer()
	var names := {200:"OK",400:"Bad Request",401:"Unauthorized",403:"Forbidden",404:"Not Found",405:"Method Not Allowed",409:"Conflict",413:"Payload Too Large",429:"Too Many Requests",503:"Service Unavailable"}
	if content.size()>MAX_RESPONSE:
		content = '{"error":"Снимок слишком большой"}'.to_utf8_buffer()
		code = 503
		content_type = "application/json; charset=utf-8"
	var header := ("HTTP/1.1 %d %s\r\n" % [code,names.get(code,"Error")])+("Content-Type: %s\r\n" % content_type)+("Content-Length: %d\r\n" % content.size())+"Connection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nX-Frame-Options: DENY\r\nContent-Security-Policy: default-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n\r\n"
	var output := header.to_utf8_buffer()
	output.append_array(content)
	return output

func _json(code: int, body: Dictionary) -> PackedByteArray:
	return _response(code,"application/json; charset=utf-8",JSON.stringify(body))

func _request(data: PackedByteArray) -> PackedByteArray:
	# CRLF delimiter is ASCII, so find its byte offset rather than slicing
	# a Unicode body by character offsets.
	var end := -1
	for i: int in range(maxi(0,data.size()-3)):
		if data[i]==13 and data[i+1]==10 and data[i+2]==13 and data[i+3]==10:
			end=i
			break
	if end<0:
		return _json(413,{"error":"Заголовок слишком длинный"}) if data.size()>MAX_HEADER else PackedByteArray()
	if end>MAX_HEADER:
		return _json(413,{"error":"Заголовок слишком длинный"})
	var lines := data.slice(0,end).get_string_from_ascii().split("\r\n")
	var parts := lines[0].split(" ")
	if parts.size()!=3 or parts[2]!="HTTP/1.1" or parts[1].length()>64:
		return _json(400,{"error":"Неверный запрос"})
	var method: String = parts[0]
	var path: String = parts[1]
	if method not in ["GET","POST"]:
		return _json(405,{"error":"Метод запрещён"})
	var headers := {}
	for i: int in range(1,lines.size()):
		var split := lines[i].find(":")
		if split<=0:
			return _json(400,{"error":"Неверный заголовок"})
		var key := lines[i].left(split).to_lower()
		if key.strip_edges()!=key or headers.has(key):
			return _json(400,{"error":"Повторный или неверный заголовок"})
		headers[key] = lines[i].substr(split+1).strip_edges()
	var expected_host := "%s:%d" % [address,port]
	var expected_origin := "http://"+expected_host
	if headers.get("host","")!=expected_host or (headers.has("origin") and headers.origin!=expected_origin) or (method=="POST" and headers.get("origin","")!=expected_origin):
		return _json(403,{"error":"Требуется исходный локальный адрес"})
	if headers.has("transfer-encoding") or headers.has("expect"):
		return _json(400,{"error":"Формат передачи запрещён"})
	var length_text: String = headers.get("content-length","0")
	if length_text.length()>5 or not length_text.is_valid_int() or str(int(length_text))!=length_text:
		return _json(400,{"error":"Неверный размер тела"})
	var length := int(length_text)
	if length<0 or length>MAX_BODY:
		return _json(413,{"error":"Слишком большое тело"})
	if method=="GET" and length!=0:
		return _json(400,{"error":"GET без тела"})
	if data.size()<end+4+length:
		return PackedByteArray()
	if data.size()!=end+4+length:
		return _json(400,{"error":"Лишние данные"})
	if path=="/" and method=="GET":
		return _response(200,"text/html; charset=utf-8",PAGE.HTML)
	if path not in ["/api/pair","/api/state","/api/order","/api/ready","/api/leave"]:
		return _json(404,{"error":"Неизвестный адрес"})
	if not _match_active():
		return _json(503,{"error":"Партия не запущена"})
	var body := {}
	if method=="POST":
		if headers.get("content-type","").split(";")[0]!="application/json" or length==0:
			return _json(400,{"error":"Ожидается JSON"})
		var parsed: Variant = JSON.parse_string(data.slice(end+4).get_string_from_utf8())
		if not parsed is Dictionary:
			return _json(400,{"error":"Ожидается объект JSON"})
		body = parsed
	if path=="/api/pair" and method=="POST":
		return _pair(body)
	if token.is_empty() or headers.get("authorization","")!="Bearer "+token:
		return _json(401,{"error":"Нужно подключить телефон по PIN"})
	if path=="/api/state" and method=="GET":
		_touch()
		return _json(200,_state())
	if method!="POST":
		return _json(405,{"error":"Метод запрещён"})
	if not connected:
		return _json(409,{"error":"Сначала обновите состояние"})
	_touch()
	if path=="/api/leave":
		if not body.is_empty():
			return _json(400,{"error":"Неверный формат"})
		token = ""
		last_sequence = 0
		last_ack.clear()
		last_payload = ""
		new_pin()
		_set_connected(false)
		return _json(200,{"accepted":true})
	if path=="/api/order" or path=="/api/ready":
		return _command(path,body)
	return _json(405,{"error":"Метод запрещён"})

func _pair(body: Dictionary) -> PackedByteArray:
	var now := Time.get_ticks_msec()
	if now-pair_window>=60000:
		pair_window=now
		pair_attempts=0
	if pair_attempts>=6:
		return _json(429,{"error":"Слишком много попыток. Подождите минуту"})
	pair_attempts += 1
	if body.size()!=1 or not body.get("pin") is String or body.pin.length()!=8 or body.pin!=pin:
		return _json(403,{"error":"Неверный PIN"})
	if not token.is_empty():
		return _json(409,{"error":"P2 уже закреплён за другим браузером"})
	token = Crypto.new().generate_random_bytes(24).hex_encode()
	last_sequence=0
	last_ack.clear()
	last_payload=""
	_touch()
	return _json(200,{"token":token,"state":_state()})

func _touch() -> void:
	idle_at = Time.get_ticks_msec()
	_set_connected(true)

static func integer(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	var f := float(value)
	return is_finite(f) and f>=low and f<=high and floorf(f)==f

func _command(path: String, body: Dictionary) -> PackedByteArray:
	var now := Time.get_ticks_msec()
	if now-order_window>=1000:
		order_window=now
		orders=0
	if orders>=20:
		return _json(429,{"error":"Слишком много действий"})
	orders+=1
	if not integer(body.get("seq"),1,MAX_SEQUENCE) or not integer(body.get("epoch"),0,MAX_SEQUENCE):
		return _json(400,{"error":"Неверный номер команды"})
	var seq := int(body.seq)
	var intent: Variant = body.get("command")
	if path=="/api/order":
		if body.size()!=3 or not Network.canonical_command(intent):
			return _json(400,{"error":"Неверный приказ"})
	elif body.size()!=3 or not body.get("ready") is bool:
		return _json(400,{"error":"Неверная готовность"})
	var payload := path+JSON.stringify(body)
	if seq==last_sequence and payload==last_payload:
		return _json(200,last_ack)
	if seq!=last_sequence+1:
		return _json(409,{"error":"Неактуальный номер команды","next_seq":last_sequence+1})
	last_sequence=seq
	last_payload=payload
	var accepted := false
	var message := "План обновлён · обновите состояние"
	if int(body.epoch)==_plan_epoch():
		if path=="/api/order":
			var result: Dictionary = _apply_order(intent)
			accepted=bool(result.accepted)
			message=str(result.message)
		else:
			accepted=_set_ready(bool(body.ready),int(body.epoch))
			message="Готовность подтверждена" if accepted else "Готовность недоступна"
	game.refresh()
	game.queue_redraw()
	last_ack={"seq":seq,"accepted":accepted,"message":message,"state":_state()}
	return _json(200,last_ack)

func _state() -> Dictionary:
	if _duel_active():
		# The separate duel adapter publishes only P2's actionable board,
		# with the other player's public scoreboard for comparison.
		var duel_snapshot: Dictionary = game.local_duel.make_snapshot(game)
		duel_snapshot.mode = "duel"
		duel_snapshot.next_seq = last_sequence+1
		return duel_snapshot
	var snapshot: Dictionary = game.coop.make_snapshot(game)
	snapshot.mode = "coop"
	snapshot.next_seq=last_sequence+1
	snapshot.map_name=game.NAMES.get(game.map_id,game.map_id)
	snapshot.cells=[]
	var legal: Dictionary = game.active_build_slots
	for cell: String in game.active_target_slots:
		snapshot.cells.append({"id":cell,"build":legal.has(cell),"reason":game.block_reason(game.map_id,cell)})
	snapshot.actions=[]
	for action: String in game.coop.options_for(game):
		snapshot.actions.append({"id":action,"label":game.coop.action_caption_for(game,action)})
	snapshot.can_act=game.coop.can_act(game) and game.pending_sale==null
	return snapshot

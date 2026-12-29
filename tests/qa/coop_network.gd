# Real two-peer ENet loopback transport (without changing user network settings).
# godot --headless --path . --script res://tests/qa/coop_network.gd
extends SceneTree

const Network := preload("res://scripts/core/coop_network.gd")
var host: Network
var client: Network
var checks := 0
var failures := 0
var handled: Array[Dictionary] = []
var notices: Array = []
var acknowledgements: Dictionary = {}
var readiness: Array = []
var snapshots: Array = []
var spent := 0
var plan_epoch := 4

func _initialize() -> void:
	create_timer(35).timeout.connect(func() -> void:
		push_error("LAN test timed out")
		quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func wait_for(predicate: Callable, seconds := 4.0) -> bool:
	var start := Time.get_ticks_msec()
	while not bool(predicate.call()):
		if Time.get_ticks_msec() - start > int(seconds*1000):
			return false
		await create_timer(.01).timeout
	return true

func handle(command: Dictionary, sequence: int) -> void:
	handled.append(command.duplicate())
	if command.action_key == "build:mg_nest" and spent == 0:
		spent += 80
		host.acknowledge(sequence,true,"Построено")
	elif command.action_key == "select":
		host.acknowledge(sequence,true,"Выбрано")
	else:
		host.acknowledge(sequence,false,"Не хватает ресурсов")

func ready(value: bool, epoch: int) -> void:
	if epoch == plan_epoch:
		readiness.append(value)

func inject(packet: Dictionary) -> void:
	check(client._send(packet,1),"raw loopback test packet sent")

func send_raw_bytes(bytes: PackedByteArray) -> void:
	client.peer.set_target_peer(1)
	client.peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	check(client.peer.put_packet(bytes) == OK,"real raw bytes sent over ENet")


func raw(seq: int, command: Variant, nonce := "") -> Dictionary:
	return {"p":Network.PROTOCOL,"type":"command","session":client.session if nonce.is_empty() else nonce,"seq":seq,"command":command}

func attach_client() -> void:
	client = Network.new()
	root.add_child(client)
	client.command_ack.connect(func(seq: int, accepted: bool, message: String) -> void:
		acknowledgements[seq] = [accepted,message])
	client.snapshot_received.connect(func(s: Dictionary) -> void: snapshots.append(s.duplicate(true)))
	client.connection_changed.connect(func(connected: bool,text: String) -> void: notices.append(["client",connected,text]))

func run() -> void:
	host = Network.new()
	root.add_child(host)
	host.guest_command_received.connect(handle)
	host.guest_ready_changed.connect(ready)
	host.connection_changed.connect(func(connected: bool,text: String) -> void: notices.append(["host",connected,text]))
	check(host.start_host(0,"127.0.0.1") == ERR_INVALID_PARAMETER,"reject invalid port")
	var port := 31820
	var error: Error = ERR_CANT_CREATE
	for i: int in 10:
		port += 1
		error = host.start_host(port,"127.0.0.1")
		if error == OK:
			break
	check(error == OK and host.mode == "host" and not host.connected,"actual ENet localhost host")
	if error != OK:
		quit(1)
		return
	attach_client()
	check(client.join_host("127.0.0.1",port) == OK,"real client connects")
	check(await wait_for(func() -> bool: return host.connected and client.connected),"handshake completed")
	check(host.guest_id > 1 and host.session == client.session and client.session.length() == 32,"deterministic host/guest session")
	var first_session := client.session
	check(host.send_command({"slot":"a1","action_key":"build:mg_nest"}) == -1,"host transport cannot masquerade as guest")
	check(not client.publish_snapshot({"money":99999}),"guest cannot publish snapshot")
	check(not client.acknowledge(1,true,"fake"),"guest cannot acknowledge command")
	check(host.publish_snapshot({"map_id":"river","money":300,"base_hp":15,"wave":0,"wave_limit":12,"plan_epoch":plan_epoch,"p1":{"slot":"bridge","ready":false},"p2":{"slot":"a1","ready":false},"towers":[],"enemies":[]}),"host snapshot sent")
	check(await wait_for(func() -> bool: return snapshots.size() == 1),"client receives authoritative snapshot")
	check(client.last_snapshot.get("money") == 300 and client.last_snapshot.get("p2",{}).slot == "a1","snapshot content")
	var command := {"slot":"a1","action_key":"build:mg_nest"}
	check(client.send_command(command) == 1,"first canonical order")
	check(await wait_for(func() -> bool: return acknowledgements.has(1)),"first ack")
	check(acknowledgements[1][0] and spent == 80 and handled.size() == 1,"host authority spends once")
	inject(raw(1,command))
	await create_timer(.1).timeout
	check(spent == 80 and handled.size() == 1,"duplicate replay never reexecutes")
	check(client.send_command({"slot":"a1","action_key":"build:mg_nest"}) == 2,"second distinct order")
	check(await wait_for(func() -> bool: return acknowledgements.has(2)),"second ack")
	check(not acknowledgements[2][0] and spent == 80,"authority rejection honored")
	check(client.send_command({"slot":"a1","action_key":"money:9999"}) == -1,"reject unsupported command shape")
	check(client.send_command({"slot":"m8","action_key":"select"}) == -1,"reject invalid canonical slot")
	check(client.send_command({"slot":"a1","action_key":"select","money":100}) == -1,"reject extra fields")
	# Raw malformed/future/stale-session packets do not enter the game.
	inject(raw(500,{"slot":"a1","action_key":"select"}))
	inject(raw(3,{"slot":"a1","action_key":"select"},"old-session"))
	inject({"p":Network.PROTOCOL,"type":"snapshot","session":client.session,"revision":900,"state":{"money":99999}})
	inject({"p":Network.PROTOCOL,"type":"ready","session":client.session,"value":true,"epoch":-99})
	send_raw_bytes("{broken JSON".to_utf8_buffer())
	send_raw_bytes("x".repeat(Network.MAX_CLIENT_PACKET+1).to_utf8_buffer())
	await create_timer(.1).timeout
	check(handled.size() == 2 and spent == 80 and readiness.is_empty() and host._last_sequence == 2,"malformed packets/gaps/spoof ignored")
	check(client.send_command({"slot":"b2","action_key":"select"}) == 3,"legitimate next sequence after malicious packets")
	check(await wait_for(func() -> bool: return acknowledgements.has(3)),"third ack")
	check(handled.size() == 3 and acknowledgements[3][0],"canonical selection reaches host")
	check(client.set_ready(true,plan_epoch-1),"old epoch submitted for host validation")
	check(client.set_ready(true,plan_epoch),"current epoch ready sent")
	check(await wait_for(func() -> bool: return readiness.size() == 1),"host accepted only matching epoch")
	check(readiness == [true],"old ready ignored by authority")
	check(client.set_ready(false),"implicit current epoch from live snapshot")
	check(await wait_for(func() -> bool: return readiness.size() == 2),"explicit unready")
	check(readiness == [true,false],"ready state boolean, not toggle")
	# Wrong version hello and third peer cannot join while guest is present.
	var extra := Network.new()
	root.add_child(extra)
	extra.join_host("127.0.0.1",port)
	await create_timer(.3).timeout
	check(not extra.connected and host.connected and client.connected,"only one guest admitted")
	extra.stop()
	extra.queue_free()
	client.stop()
	check(await wait_for(func() -> bool: return not host.connected),"client leaving releases host")
	check(host.mode == "host" and host.guest_id == 0,"host remains listening")
	check(client.send_command(command) == -1 and client.last_snapshot.is_empty(),"offline cannot issue commands")
	# Raw incompatible ENet peer, deliberately not the normal client wrapper.
	var incompatible := ENetMultiplayerPeer.new()
	check(incompatible.create_client("127.0.0.1",port) == OK,"incompatible peer reaches socket")
	check(await wait_for(func() -> bool:
		incompatible.poll()
		return incompatible.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED),"incompatible peer connects at transport level")
	incompatible.set_target_peer(1)
	incompatible.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	incompatible.put_packet(JSON.stringify({"p":999,"type":"hello"}).to_utf8_buffer())
	incompatible.get_host().flush()
	check(await wait_for(func() -> bool:
		incompatible.poll()
		return host.guest_id == 0 and not host.connected),"wrong protocol cannot enter game")
	incompatible.close()
	acknowledgements.clear()
	check(client.join_host("127.0.0.1",port) == OK,"reconnect")
	check(await wait_for(func() -> bool: return host.connected and client.connected),"new handshake")
	check(client.session != first_session and host._last_sequence == 0,"new session and sequence range")
	inject(raw(1,command,first_session))
	await create_timer(.1).timeout
	check(host._last_sequence == 0 and spent == 80,"stale prior session rejected")
	check(client.send_command({"slot":"c3","action_key":"select"}) == 1,"reconnect next command starts at one")
	check(await wait_for(func() -> bool: return acknowledgements.has(1)),"reconnected ack")
	check(acknowledgements[1][0] and spent == 80 and handled.size() == 4,"new session executes only new action")
	# Simulate a malicious client bypassing local validation of a next
	# sequence; host rejects it and consumes its sequence without execution.
	client._send_sequence = 2
	inject(raw(2,{"slot":"a1","action_key":"build:mg_nest","money":99999}))
	check(await wait_for(func() -> bool: return acknowledgements.has(2)),"malformed canonical packet acknowledged")
	check(not acknowledgements[2][0] and handled.size() == 4 and spent == 80,"malformed next sequence has no effect")
	check(client.send_command({"slot":"d4","action_key":"select"}) == 3,"next legitimate sequence after malformed packet")
	check(await wait_for(func() -> bool: return acknowledgements.has(3)),"next sequence acknowledged")
	check(acknowledgements[3][0] and handled.size() == 5,"only canonical action reached host")
	host.stop()
	check(await wait_for(func() -> bool: return not client.connected),"host shutdown disconnects guest")
	check(client.mode == "offline" and client.last_snapshot.is_empty(),"client leaves authoritative view")
	client.stop()
	host.queue_free()
	client.queue_free()
	await process_frame
	print("LAN two ENet peers: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))

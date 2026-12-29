extends Node
## Opt-in lobby and authoritative host bridge. The guest remains in the menu
## and sees a separate remote panel, never running another Battle instance.
const DEFAULT_PORT := 26840
const NETWORK_PATH := "res://scripts/core/coop_network.gd"
const PANEL_PATH := "res://scripts/core/coop_remote_panel.gd"
var game: Node
var network: Node
var panel: Node
var lobby: AcceptDialog
var status_label: Label
var mode := ""
var connected := false
var port := DEFAULT_PORT
var _elapsed := 0.0

func bind(owner: Node) -> void:
	game = owner
	if not ResourceLoader.exists(NETWORK_PATH) or not ResourceLoader.exists(PANEL_PATH):
		return
	var transport_script := load(NETWORK_PATH) as Script
	var panel_script := load(PANEL_PATH) as Script
	if not transport_script or not panel_script:
		return
	network = transport_script.new()
	network.name = "CoopNetwork"
	add_child(network)
	network.connection_changed.connect(_connection_changed)
	network.guest_command_received.connect(_guest_command)
	network.guest_ready_changed.connect(_guest_ready)
	panel = panel_script.new()
	panel.name = "CoopRemotePanel"
	panel.hide()
	add_child(panel)
	panel.closed.connect(_guest_closed)

func available() -> bool:
	return is_instance_valid(network) and is_instance_valid(panel)

func modal_open() -> bool:
	return (is_instance_valid(lobby) and lobby.visible) or mode == "guest"

func hide_lobby() -> void:
	if is_instance_valid(lobby):
		lobby.hide()

func host_waiting() -> bool:
	return mode == "host" and not connected

func host_status() -> String:
	return "LAN · P2 подключён" if connected else "LAN · порт %d · ожидание P2" % port

func open() -> void:
	if not available() or not game.in_menu or game.menu_page != "quick":
		return
	game.close_menu_dialogs()
	if is_instance_valid(lobby):
		lobby.queue_free()
	lobby = AcceptDialog.new()
	var content: VBoxContainer = game.configure_dialog(lobby,"LAN · Кооператив P1/P2","Назад",Vector2i(700,420))
	var desc := Label.new()
	desc.text = "Хост создаёт общую оборону; гость управляет P2 на отдельном экране. Хост владеет бюджетом, волнами и состоянием игры. Для Hamachi подключитесь к одной сети и укажите IPv4 хоста."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(desc)
	var address := LineEdit.new()
	address.name = "HostAddress"
	address.placeholder_text = "IPv4 хоста (например, Hamachi)"
	address.text = "127.0.0.1"
	address.max_length = 128
	content.add_child(address)
	var port_row := HBoxContainer.new()
	var caption := Label.new()
	caption.text = "UDP-порт"
	port_row.add_child(caption)
	var number := SpinBox.new()
	number.name = "HostPort"
	number.min_value = 1024
	number.max_value = 65535
	number.value = port
	number.rounded = true
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_row.add_child(number)
	content.add_child(port_row)
	var host_button := Button.new()
	host_button.name = "HostGame"
	host_button.text = "Создать хост · P1"
	host_button.custom_minimum_size.y = 42
	content.add_child(host_button)
	var join_button := Button.new()
	join_button.name = "JoinGame"
	join_button.text = "Присоединиться · P2"
	join_button.custom_minimum_size.y = 42
	content.add_child(join_button)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.text = "Друг вводит адрес хоста и тот же порт. Подключение только по вашему нажатию."
	content.add_child(status_label)
	host_button.pressed.connect(func() -> void:
		var result := start_host(int(number.value))
		if result != OK:
			status_label.text = "Не удалось создать хост: "+error_string(result))
	join_button.pressed.connect(func() -> void:
		var result := join_host(address.text.strip_edges(),int(number.value))
		if result != OK:
			status_label.text = "Не удалось подключиться: "+error_string(result))
	lobby.popup_centered(game.bounded_dialog_size(Vector2i(700,420)))

func start_host(requested_port := DEFAULT_PORT, bind_address := "*") -> Error:
	if not available() or not game.in_menu or game.menu_page != "quick":
		return ERR_UNAVAILABLE
	stop()
	port = requested_port
	mode = "host"
	var result: Error = network.start_host(requested_port,bind_address)
	if result != OK:
		mode = ""
		return result
	hide_lobby()
	game.set_coop_mode()
	game.choose_mode(false)
	game.message = host_status()
	_publish()
	return OK

func join_host(address: String, requested_port := DEFAULT_PORT) -> Error:
	if not available() or not game.in_menu or address.is_empty():
		return ERR_INVALID_PARAMETER
	stop()
	port = requested_port
	mode = "guest"
	# Bind before connecting so the panel sees connection events.
	panel.bind(network)
	var result: Error = network.join_host(address,requested_port)
	if result != OK:
		mode = ""
		return result
	hide_lobby()
	if panel is Window:
		panel.popup_centered(game.bounded_dialog_size(Vector2i(1100,700)))
	else:
		panel.show()
	return OK

func stop() -> void:
	var previous := mode
	mode = ""
	connected = false
	_elapsed = 0.0
	if is_instance_valid(panel):
		panel.hide()
	if is_instance_valid(network):
		network.stop()
	if previous == "host" and game.coop.active:
		game.coop.clear_ready()

func _guest_closed() -> void:
	if mode == "guest":
		stop()
		game.refresh()
		game.queue_redraw()

func _connection_changed(value: bool, detail: String) -> void:
	var before := connected
	connected = value
	if mode != "host" or not game.coop.active:
		return
	if before != connected:
		game.coop.clear_ready()
		if before and not connected and game.wave.active and not game.ended:
			game.paused = true
			game.message = "P2 отключился · бой на паузе"
		else:
			game.message = host_status()
		game.refresh()
	_publish()

func _guest_command(command: Dictionary, sequence: int) -> void:
	if mode != "host" or not connected or not game.coop.active:
		network.acknowledge(sequence,false,"Хост не в кооперативной партии")
		return
	var result: Dictionary = game.coop.apply_remote(game,command)
	network.acknowledge(sequence,bool(result.accepted),str(result.message))
	game.refresh()
	game.queue_redraw()
	_publish()

func _guest_ready(value: bool, epoch: int) -> void:
	if mode != "host" or not connected or not game.coop.active:
		return
	if not game.coop_set_network_ready(value,epoch):
		game.coop.last_result = "План обновлён · подтвердите готовность заново"
	_publish()

func _publish() -> void:
	if mode == "host" and connected and game.coop.active:
		var snapshot: Dictionary = game.coop.make_snapshot(game)
		if not snapshot.is_empty():
			network.publish_snapshot(snapshot)

func _process(dt: float) -> void:
	if mode != "host" or not connected:
		return
	_elapsed += dt
	if _elapsed >= 0.12:
		_elapsed = 0
		_publish()

extends Node
## Opt-in lobby and authoritative host bridge. The guest remains in the menu
## and sees a separate remote panel, never running another Battle instance.
const DEFAULT_PORT := 26840
const NETWORK_PATH := "res://scripts/core/coop_network.gd"
const PANEL_PATH := "res://scripts/core/coop_remote_panel.gd"
const Phone := preload("coop_phone_http.gd")
var phone: Node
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
	phone = Phone.new()
	phone.name = "CoopPhoneHTTP"
	add_child(phone)
	phone.bind(game)
	phone.connection_changed.connect(_connection_changed)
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

func is_network_host() -> bool:
	return mode in ["host","phone"]

func host_waiting() -> bool:
	return is_network_host() and not connected

func host_status() -> String:
	if mode == "phone":
		return "Телефон · P2 подключён" if connected else "Телефон · %s · PIN %s" % [phone.url(),phone.pin]
	return "LAN · P2 подключён" if connected else "LAN · порт %d · ожидание P2" % port

func open() -> void:
	if not available() or not game.in_menu or game.menu_page != "quick":
		return
	game.close_menu_dialogs()
	if is_instance_valid(lobby):
		lobby.queue_free()
	lobby = AcceptDialog.new()
	var competitive: bool = game.local_duel_choice
	var content: VBoxContainer = game.configure_dialog(lobby,"Сеть · Дуэль P1/P2" if competitive else "Сеть · Кооператив P1/P2","Назад",Vector2i(700,620))
	var desc := Label.new()
	desc.text = "Дуэль на одном мониторе: P1 управляет левой картой, телефон P2 — правой. Для дуэли используйте браузерный пульт ниже." if competitive else "ПК + ПК: LAN / Hamachi, UDP. Для телефона ниже откройте локальный браузерный пульт (TCP). В обоих вариантах хост владеет общей игрой."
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
	host_button.disabled = competitive
	content.add_child(host_button)
	var join_button := Button.new()
	join_button.name = "JoinGame"
	join_button.text = "Присоединиться · P2"
	join_button.custom_minimum_size.y = 42
	join_button.disabled = competitive
	content.add_child(join_button)
	var separator := HSeparator.new()
	content.add_child(separator)
	var phone_title := Label.new()
	phone_title.text = "ПК + телефон · браузерный пульт"
	phone_title.add_theme_font_size_override("font_size",19)
	content.add_child(phone_title)
	var phone_desc := Label.new()
	phone_desc.text = "Подключите телефон к той же доверенной Wi-Fi/LAN. Выберите локальный IPv4 компьютера, затем откройте показанный адрес в браузере телефона и введите PIN. Без установки и внешнего сервера."
	phone_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(phone_desc)
	var ip_picker := OptionButton.new()
	ip_picker.name = "PhoneAddress"
	var choices: Array[String] = Phone.local_addresses()
	for ip: String in choices:
		ip_picker.add_item(ip)
	if choices.is_empty():
		ip_picker.add_item("Нет частного IPv4")
		ip_picker.disabled = true
	content.add_child(ip_picker)
	var phone_port := SpinBox.new()
	phone_port.name = "PhonePort"
	phone_port.min_value = 1024
	phone_port.max_value = 65535
	phone_port.value = Phone.DEFAULT_PORT
	phone_port.rounded = true
	var tcp_row := HBoxContainer.new()
	var tcp_caption := Label.new()
	tcp_caption.text = "TCP-порт"
	tcp_row.add_child(tcp_caption)
	phone_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcp_row.add_child(phone_port)
	content.add_child(tcp_row)
	var phone_button := Button.new()
	phone_button.name = "HostPhone"
	phone_button.text = "Создать пульт телефона · P1"
	phone_button.custom_minimum_size.y = 42
	phone_button.disabled = choices.is_empty()
	content.add_child(phone_button)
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
	phone_button.pressed.connect(func() -> void:
		if ip_picker.selected < 0 or choices.is_empty():
			return
		var result := start_phone(int(phone_port.value),choices[ip_picker.selected])
		if result != OK:
			status_label.text = "Не удалось открыть пульт: "+error_string(result))
	lobby.popup_centered(game.bounded_dialog_size(Vector2i(700,620)))

func start_host(requested_port := DEFAULT_PORT, bind_address := "*") -> Error:
	if not available() or not game.in_menu or game.menu_page != "quick" or game.local_duel_choice:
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

func start_phone(requested_port := Phone.DEFAULT_PORT, bind_address := "") -> Error:
	if not is_instance_valid(phone) or not game.in_menu or game.menu_page != "quick":
		return ERR_UNAVAILABLE
	stop()
	mode = "phone"
	var result: Error = phone.start_host(requested_port,bind_address)
	if result != OK:
		mode = ""
		return result
	hide_lobby()
	if not game.local_duel_choice:
		game.set_coop_mode()
	game.choose_mode(false)
	game.message = host_status()
	game.refresh()
	game.queue_redraw()
	return OK


func reset_phone_pairing() -> bool:
	if mode != "phone" or connected or not phone.reset_pairing():
		return false
	game.message = host_status()
	game.refresh()
	game.queue_redraw()
	return true


func join_host(address: String, requested_port := DEFAULT_PORT) -> Error:
	if not available() or not game.in_menu or address.is_empty() or game.local_duel_choice:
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
	if is_instance_valid(phone):
		phone.stop()
	if previous in ["host","phone"] and game.coop.active:
		game.coop.clear_ready()
	if previous == "phone" and game.local_duel.active:
		game.local_duel.clear_ready()

func _guest_closed() -> void:
	if mode == "guest":
		stop()
		game.refresh()
		game.queue_redraw()

func _connection_changed(value: bool, detail: String) -> void:
	var before := connected
	connected = value
	if mode == "phone" and game.local_duel.active:
		if before != connected:
			game.local_duel.clear_ready()
			if before and not connected and game.local_duel.result.is_empty() and game.local_duel.round_open:
				game.paused = true
				game.local_duel.p2.paused = true
				game.message = "P2 отключился · обе карты на паузе"
			else:
				game.message = host_status()
			game.refresh()
		return
	if not is_network_host() or not game.coop.active:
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

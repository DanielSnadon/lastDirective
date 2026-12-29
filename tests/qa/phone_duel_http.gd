# Real HTTP browser transport against two independent Battle states in the
# one-monitor PvP scene. Loopback only, no external service/device required.
extends SceneTree
const Phone := preload("res://scripts/core/coop_phone_http.gd")
var checks:=0
var failures:=0
var game: Node
var request: HTTPRequest
var origin: String
var token: String
func _initialize() -> void:
	create_timer(70).timeout.connect(func()->void:quit(2))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func call_api(path: String, data: Variant=null, credential: String="") -> Dictionary:
	var headers:=PackedStringArray()
	if not credential.is_empty():
		headers.append("Authorization: Bearer "+credential)
	var method:=HTTPClient.METHOD_GET
	var encoded:=""
	if data!=null:
		method=HTTPClient.METHOD_POST
		headers.append("Content-Type: application/json")
		headers.append("Origin: "+origin)
		encoded=JSON.stringify(data)
	var err:=request.request(origin+path,headers,method,encoded)
	if err!=OK:
		check(false,"request failed "+path)
		return {"code":0,"body":{}}
	var reply: Array=await request.request_completed
	var body: Variant=JSON.parse_string(reply[3].get_string_from_utf8())
	return {"code":reply[1],"body":body if body is Dictionary else {}}
func state() -> Dictionary:
	var r:=await call_api("/api/state",null,token)
	check(r.code==200,"authorized duel snapshot")
	return r.body
func order(snapshot: Dictionary, slot: String, action: String) -> Dictionary:
	return {"seq":snapshot.next_seq,"epoch":snapshot.plan_epoch,"command":{"slot":slot,"action_key":action}}
func run() -> void:
	root.size=Vector2i(1600,800)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	request=HTTPRequest.new()
	request.timeout=5
	root.add_child(request)
	game.open_menu_page("quick")
	game.select_map("river")
	game.set_local_duel_mode()
	game.coop_lan.open()
	await process_frame
	check(game.coop_lan.lobby.visible and game.coop_lan.lobby.find_child("HostPhone",true,false)!=null,"real PvP network lobby has browser choice")
	game.close_menu_dialogs()
	var port:=42000+int(Time.get_ticks_msec()%10000)
	var err: Error=game.coop_lan.start_phone(port,"127.0.0.1")
	for i: int in 10:
		if err==OK:break
		port+=1
		err=game.coop_lan.start_phone(port,"127.0.0.1")
	check(err==OK and game.local_duel.active and not game.coop.active,"real host enters duel instead of shared co-op")
	if err!=OK or not game.local_duel.active:
		quit(1)
		return
	var p2: Node=game.local_duel.p2
	check(is_instance_valid(p2) and p2!=game and p2.towers.is_empty() and game.towers.is_empty(),"separate authoritative boards")
	origin="http://127.0.0.1:"+str(port)
	check(game.coop_lan.host_waiting() and game.buttons.start.disabled,"host waits for authorized P2")
	var r:=await call_api("/api/state")
	check(r.code==401,"duel state requires authorization")
	r=await call_api("/api/pair",{"pin":game.coop_lan.phone.pin})
	check(r.code==200 and game.coop_lan.connected,"actual phone pairing")
	token=r.body.get("token","")
	if token.is_empty():
		quit(1)
		return
	r=await call_api("/api/pair",{"pin":game.coop_lan.phone.pin})
	check(r.code==409,"another browser cannot become third player")
	var snap:=await state()
	check(snap.mode=="duel" and snap.cells.size()==144 and snap.money==p2.money and snap.opponent.money==game.money,"phone snapshots own economy/board plus public opponent stats")
	check(snap.base_hp==p2.hp and snap.opponent.base_hp==game.hp and snap.towers.is_empty(),"two independent health counters")
	var p1_cell: String=game.selected
	check(p2.active_build_slots.has(p1_cell),"both boards have same legal coordinate")
	var p1_budget: int=game.money
	var p2_budget: int=p2.money
	var mg: int=game.Tower.DATA["mg_nest"][0]
	game.issue("build","mg_nest")
	check(game.towers.has(p1_cell) and not p2.towers.has(p1_cell) and game.money==p1_budget-mg and p2.money==p2_budget,"P1 purchase does not affect P2")
	snap=await state()
	check(snap.money==p2_budget and snap.towers.is_empty() and snap.opponent.money==p1_budget-mg,"P2 never receives/control P1 towers")
	var req:=order(snap,p1_cell,"select")
	r=await call_api("/api/order",req,token)
	check(r.code==200 and r.body.accepted and p2.selected==p1_cell and game.selected==p1_cell,"P2 independently selects same coordinate")
	snap=await state()
	req=order(snap,p1_cell,"build:mg_nest")
	r=await call_api("/api/order",req,token)
	check(r.code==200 and r.body.accepted and p2.towers.has(p1_cell) and game.towers.has(p1_cell) and p2.towers[p1_cell]!=game.towers[p1_cell],"same coordinate builds distinct actual tower")
	check(p2.money==p2_budget-mg and game.money==p1_budget-mg,"phone spends exclusively its own budget")
	var duplicate:=await call_api("/api/order",req,token)
	check(duplicate.code==200 and p2.money==p2_budget-mg and game.money==p1_budget-mg,"exact replay never double spends")
	req.command.action_key="upgrade"
	r=await call_api("/api/order",req,token)
	check(r.code==409 and p2.towers[p1_cell].profile.level==0 and game.towers[p1_cell].profile.level==0,"altered replay rejected")
	snap=await state()
	var forged:=order(snap,p1_cell,"upgrade")
	forged.command.player=1
	r=await call_api("/api/order",forged,token)
	check(r.code==400 and game.towers[p1_cell].profile.level==0,"explicit P1 board targeting request rejected")
	var old_budget: int=game.money
	forged=order(snap,p1_cell,"money:9999")
	r=await call_api("/api/order",forged,token)
	check(r.code==400 and game.money==old_budget,"unrecognized action rejected")
	var legal_cell: String=""
	for c: Dictionary in snap.cells:
		if c.build and c.id!=p1_cell:
			legal_cell=c.id
			break
	var stale:=order(snap,legal_cell,"build:mg_nest")
	game.selected=legal_cell
	game.issue("build","mg_nest")
	check(game.towers.has(legal_cell),"P1 builds separate tile")
	r=await call_api("/api/order",stale,token)
	check(r.code==200 and not r.body.get("accepted",true) and not p2.towers.has(legal_cell),"old plan rejected on P2 without charge")
	snap=await state()
	r=await call_api("/api/order",order(snap,legal_cell,"build:mg_nest"),token)
	check(r.code==200 and r.body.accepted and p2.towers.has(legal_cell) and p2.money==p2_budget-2*mg and game.money==p1_budget-2*mg,"fresh P2 plan accepted independently")
	snap=await state()
	var blocked: String=""
	for c: Dictionary in snap.cells:
		if c.reason=="На дороге":
			blocked=c.id
			break
	r=await call_api("/api/order",order(snap,blocked,"build:mg_nest"),token)
	check(r.code==200 and not r.body.accepted and not p2.towers.has(blocked),"P2 road construction rejected")
	snap=await state()
	r=await call_api("/api/ready",{"seq":snap.next_seq,"epoch":snap.plan_epoch,"ready":true},token)
	check(r.code==200 and r.body.accepted and not game.wave.active and not p2.wave.active,"P2 ready alone cannot start either board")
	game.request_wave_start()
	check(game.wave.active and p2.wave.active and game.wave.index==p2.wave.index,"both players ready launch matching waves")
	var before: int=game.wave.index
	game.coop_lan.phone.idle_at=Time.get_ticks_msec()-Phone.IDLE_TIMEOUT-1
	await process_frame
	await process_frame
	check(not game.coop_lan.connected and game.paused and p2.paused,"phone disconnect pauses both boards")
	snap=await state()
	check(game.coop_lan.connected and snap.paused and game.wave.index==before and p2.wave.index==before,"same bearer reconnects exact paused duel")
	check(snap.money==p2.money and snap.opponent.money==game.money and snap.towers.size()==p2.towers.size(),"reconnect retains separate board state")
	r=await call_api("/api/leave",{},token)
	check(r.code==200 and not game.coop_lan.connected,"phone releases duel seat")
	game.open_menu()
	check(not game.coop_lan.phone.running,"leave match closes listener")
	game.queue_free()
	request.queue_free()
	await create_timer(.5).timeout
	print("Phone duel HTTP: ",checks," checks, failures: ",failures)
	quit(int(failures>0))

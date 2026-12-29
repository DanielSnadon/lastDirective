# Real HTTP requests against the actual game scene, loopback only.
extends SceneTree
const Phone := preload("res://scripts/core/coop_phone_http.gd")
var checks:=0
var failures:=0
var game: Node
var request: HTTPRequest
var origin: String
var token: String
func _initialize() -> void:
	create_timer(60).timeout.connect(func()->void:quit(2))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func call_api(path: String, data: Variant=null, credential: String="", override_origin: String="") -> Dictionary:
	var headers:=PackedStringArray()
	if not credential.is_empty():
		headers.append("Authorization: Bearer "+credential)
	var method:=HTTPClient.METHOD_GET
	var encoded:=""
	if data!=null:
		method=HTTPClient.METHOD_POST
		headers.append("Content-Type: application/json")
		headers.append("Origin: "+(origin if override_origin.is_empty() else override_origin))
		encoded=JSON.stringify(data)
	var err:=request.request(origin+path,headers,method,encoded)
	if err!=OK:
		check(false,"request start "+path+": "+str(err))
		return {"code":0,"body":{},"text":""}
	var reply: Array=await request.request_completed
	var body: String=reply[3].get_string_from_utf8()
	var parsed: Variant=JSON.parse_string(body) if path!="/" else {}
	return {"code":reply[1],"body":parsed if parsed is Dictionary else {},"text":body,"headers":reply[2]}
func state() -> Dictionary:
	var r:=await call_api("/api/state",null,token)
	check(r.code==200,"authorized snapshot")
	return r.body
func order(snapshot: Dictionary, slot: String, action: String) -> Dictionary:
	return {"seq":snapshot.next_seq,"epoch":snapshot.plan_epoch,"command":{"slot":slot,"action_key":action}}
func run() -> void:
	root.size=Vector2i(1600,800)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	request=HTTPRequest.new()
	request.timeout=5
	root.add_child(request)
	await process_frame
	check(Phone.private_ipv4("192.168.1.1") and Phone.private_ipv4("172.31.5.2") and Phone.private_ipv4("10.0.0.1") and not Phone.private_ipv4("172.32.0.1") and not Phone.private_ipv4("0.0.0.0") and not Phone.private_ipv4("8.8.8.8"),"private IPv4 policy")
	game.open_menu_page("quick")
	game.select_map("river")
	game.set_coop_mode()
	game.coop_lan.open()
	await process_frame
	check(game.coop_lan.lobby.visible and game.coop_lan.lobby.find_child("HostPhone",true,false)!=null,"actual network lobby has browser choice")
	game.close_menu_dialogs()
	check(game.coop_lan.start_phone(26841,"0.0.0.0")!=OK,"wildcard refuses")
	var port:=38000+int(Time.get_ticks_msec()%15000)
	var err: Error=game.coop_lan.start_phone(port,"127.0.0.1")
	for i: int in 10:
		if err==OK:break
		port+=1
		err=game.coop_lan.start_phone(port,"127.0.0.1")
	check(err==OK,"explicit loopback host")
	origin="http://127.0.0.1:"+str(port)
	check(game.coop.active and game.coop_lan.mode=="phone" and game.coop_lan.host_waiting() and game.buttons.start.disabled,"host waits in actual shared match")
	var r:=await call_api("/")
	check(r.code==200 and r.text.contains("LAST DIRECTIVE") and r.text.contains("/api/order") and not r.text.contains(game.coop_lan.phone.pin),"static page without PIN/secret")
	r=await call_api("/../../project.godot")
	check(r.code==404 or r.code==400,"no filesystem paths")
	r=await call_api("/api/state")
	check(r.code==401,"state requires authorization")
	r=await call_api("/api/pair",{"pin":"x".repeat(2200)})
	check(r.code==413,"oversized request rejected before JSON parsing")
	r=await call_api("/api/pair",{"pin":game.coop_lan.phone.pin},"","http://foreign.invalid")
	check(r.code==403 and not game.coop_lan.connected,"foreign origin cannot pair")
	r=await call_api("/api/pair",{"pin":"999999999"})
	check(r.code==403,"bad PIN rejected")
	r=await call_api("/api/pair",{"pin":game.coop_lan.phone.pin})
	check(r.code==200 and game.coop_lan.connected and not game.buttons.start.disabled,"real pairing admits P2 and ready button")
	token=r.body.get("token","")
	check(token.length()==48 and not r.text.contains(game.coop_lan.phone.pin),"random 192-bit bearer, PIN not returned")
	if token.is_empty():
		quit(1)
		return
	r=await call_api("/api/pair",{"pin":game.coop_lan.phone.pin})
	check(r.code==409,"second browser cannot claim P2")
	var snap:=await state()
	check(snap.cells.size()==144 and snap.map_id=="river" and snap.money==game.money and snap.actions.size()>0,"canonical full map and action state")
	var p1: String=game.selected
	var p2: String=game.coop.slot
	check(p1!=p2,"independent cursors")
	var mg: int=game.Tower.DATA["mg_nest"][0]
	var budget: int=game.money
	game.issue("build","mg_nest")
	check(game.money==budget-mg,"P1 purchase shared")
	# old epoch rejected explicitly, never spend.
	var stale:=order(snap,p2,"build:mg_nest")
	r=await call_api("/api/order",stale,token)
	check(r.code==200 and not r.body.get("accepted",true) and game.money==budget-mg,"stale plan rejects order")
	snap=await state()
	var blocked: String=""
	for c: Dictionary in snap.cells:
		if not c.build:
			blocked=c.id
			break
	r=await call_api("/api/order",order(snap,blocked,"build:mg_nest"),token)
	check(r.code==200 and not r.body.accepted and game.money==budget-mg,"invalid road construction rejected authoritatively")
	snap=await state()
	var req:=order(snap,p2,"select")
	r=await call_api("/api/order",req,token)
	check(r.code==200 and r.body.accepted and game.coop.slot==p2 and game.selected==p1,"phone cursor on monitor independent")
	snap=await state()
	req=order(snap,p2,"build:mg_nest")
	r=await call_api("/api/order",req,token)
	check(r.code==200 and r.body.accepted and game.towers.has(p2) and game.money==budget-2*mg,"phone spends shared authoritative money")
	var duplicate:=await call_api("/api/order",req,token)
	check(duplicate.code==200 and duplicate.body.accepted and game.money==budget-2*mg,"exact retry acknowledged once")
	req.command.action_key="upgrade"
	r=await call_api("/api/order",req,token)
	check(r.code==409 and game.towers[p2].profile.level==0,"changed duplicate rejected")
	snap=await state()
	r=await call_api("/api/order",{"seq":snap.next_seq,"epoch":snap.plan_epoch,"command":{"slot":"p9","action_key":"money:9999"}},token)
	check(r.code==400 and game.money==budget-2*mg,"arbitrary command rejected")
	r=await call_api("/api/order",{"seq":snap.next_seq,"epoch":snap.plan_epoch,"command":{"slot":"bridge","action_key":"select"}},token)
	check(r.code==400,"named coordinate rejected")
	r=await call_api("/api/order",{"seq":snap.next_seq,"epoch":snap.plan_epoch,"command":{"slot":"a1","action_key":"select"},"money":10000},token)
	check(r.code==400,"extra payload rejected")
	game.coop_request_ready(1)
	check(game.coop.ready[0] and not game.wave.active,"P1 ready alone cannot start")
	snap=await state()
	r=await call_api("/api/ready",{"seq":snap.next_seq,"epoch":snap.plan_epoch,"ready":true},token)
	check(r.code==200 and r.body.accepted and game.wave.active,"both players start one shared wave")
	var before_timeout: int=game.wave.index
	# Simulate clock expiry without waiting nine more seconds.
	game.coop_lan.phone.idle_at=Time.get_ticks_msec()-Phone.IDLE_TIMEOUT-1
	await process_frame
	await process_frame
	check(not game.coop_lan.connected and game.paused and game.wave.index==before_timeout,"lost phone pauses same live match")
	r=await call_api("/api/order",{"seq":snap.next_seq+1,"epoch":game.coop.plan_epoch,"command":{"slot":"a1","action_key":"select"}},token)
	check(r.code==409,"offline order cannot reconnect/mutate")
	snap=await state()
	check(game.coop_lan.connected and snap.paused and snap.wave==before_timeout and snap.money==game.money,"same token reconnects current game, preserves pause")
	check(not game.coop_lan.reset_phone_pairing(),"connected browser cannot be replaced accidentally")
	game.coop_lan.phone.idle_at=Time.get_ticks_msec()-Phone.IDLE_TIMEOUT-1
	await process_frame
	await process_frame
	var old_pin: String=game.coop_lan.phone.pin
	var key:=InputEventKey.new()
	key.keycode=KEY_F6
	key.pressed=true
	root.push_input(key,true)
	check(game.coop_lan.phone.token.is_empty() and game.coop_lan.phone.pin.length()==8 and game.coop_lan.phone.pin!=old_pin,"actual F6 revokes lost phone and shows fresh PIN")
	r=await call_api("/api/state",null,token)
	check(r.code==401,"old lost token revoked")
	r=await call_api("/api/pair",{"pin":game.coop_lan.phone.pin})
	check(r.code==200 and r.body.token!=token and game.paused and game.wave.index==before_timeout,"new browser pairs into same paused match")
	token=r.body.token
	r=await call_api("/api/leave",{},token)
	check(r.code==200 and not game.coop_lan.connected and game.coop_lan.phone.token.is_empty(),"explicit leave releases phone session")
	r=await call_api("/api/state",null,token)
	check(r.code==401,"revoked token rejected")
	game.open_menu()
	check(not game.coop_lan.phone.running and not game.coop_lan.phone.server.is_listening(),"leaving game closes listener")
	game.queue_free()
	request.queue_free()
	await create_timer(.5).timeout
	print("Phone HTTP co-op: ",checks," checks, failures: ",failures)
	quit(int(failures>0))

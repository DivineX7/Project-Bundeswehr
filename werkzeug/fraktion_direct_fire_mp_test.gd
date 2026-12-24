# Two real peers. Only the joining player issues orders, only the host fires.
extends Node

const PORT = 25672
const V = Vehicle.Kind
var bw
var game
var net
var host
var started = false
var running = false
var finished = false

func _mod_init(api):
    var args = OS.get_cmdline_user_args()
    if DisplayServer.get_name() != "headless" or not "--bw-check" in args:return
    host = "--bw-host" in args
    if not host and not "--bw-client" in args:return
    process_mode = Node.PROCESS_MODE_ALWAYS
    game = api.get_game()
    bw = api.get_se().get_node("Mod_bw_fraktion")
    net = game.net_game.get_node("NetSession")
    get_tree().create_timer(550,true,false,true).timeout.connect(finish.bind(false))
    var connection = api.load_script("mp_pair.gd").new()
    add_child(connection)
    connection.start(net,host,PORT)

func finish(ok):
    if finished:return
    finished = true
    print("FIRE ", "HOST" if host else "CLIENT", " ", "PASS" if ok else "FAIL")
    get_tree().quit(0 if ok else 1)

func _process(_dt):
    if not net or running or finished:return
    if host and not started and net.is_host() and net.clients.size()==1:
        started = true
        bw.mp.direct = 3
        var cfg = MatchConfig.new()
        cfg.mode = MatchConfig.Mode.RTS
        cfg.factions[0] = Faction.Kind.BLUE
        cfg.factions[1] = Faction.Kind.BLUE
        cfg.map_seed = 81752
        cfg.versus = true
        cfg.rts_supply = 5000
        cfg.rts_enemy_general = false
        game._start_match(cfg)
    if not bw.active or not is_instance_valid(game.command) or net.stage!=net.Stage.LIVE:return
    if host and not net.has_live_clients():return
    running = true
    get_tree().paused = false
    if host:check_host(net.clients.keys()[0])
    else:check_client()

func spawn(peer,kind,at,variant=""):
    var v = Vehicle.new()
    game.add_child(v)
    v.setup(game,kind,game.net_game.team_of_peer(peer),at,Vector3.FORWARD)
    v.force = game.net_game.force_of_peer(peer)
    if variant!="":v.set_meta(&"bw_carrier",variant)
    game.vehicles.append(v)
    bw.active._fit(v)
    return v

var fleet = []
var fixed = []
const KINDS = [V.BRADLEY,V.BRADLEY,V.BRADLEY,V.STRYKER,V.MAXXPRO,V.SAM,V.LEOPARD]
const IDS = ["","bw_wiesel_mk20","bw_wiesel_tow","","","",""]
const ORIGIN = Vector3(-178,0,-94)

func _physics_process(_dt):
    if not host:return
    # Prevent the headless RTS general driving the test vehicles into combat.
    for i in fleet.size():
        var v = fleet[i]
        if is_instance_valid(v) and not v.dead:
            v.global_position = fixed[i]
            v.global_rotation = Vector3.ZERO
            v.velocity = Vector3.ZERO

func rounds(v):
    if v.kind==V.SAM:return v.aad.rounds_fired
    if v.kind==V.LEOPARD:return v.hull_ammo.shells_max-v.hull_ammo.shells
    if v.get_meta(&"bw_unit_id","")=="bw_wiesel_tow":return v.tows_fired
    return v._mg_rounds

func check_host(peer):
    var ctrl = bw.active.direct_fire
    if not ctrl or not ctrl.tool or not ctrl.link or not ctrl.link.net.handlers.has(119):
        finish(false)
        return
    for i in KINDS.size():
        var at = ORIGIN+Vector3(i*18,0,0)
        fixed.append(at)
        fleet.append(spawn(peer,KINDS[i],at,IDS[i]))
    # A peer must not take over a vehicle belonging to another force.
    var first = fleet[0]
    var owner = first.force
    first.force = owner+1
    var b = StreamPeerBuffer.new()
    b.put_u32(ctrl.TAG)
    b.put_u8(ctrl.Action.FIRE)
    b.put_u32(game.net_game.id_of(first))
    for n in [0.0,0.0,0.0]:b.put_float(n)
    b.seek(0)
    ctrl._receive(peer,b)
    first.force = owner
    if not ctrl.hands.is_empty():
        finish(false)
        return
    var previous = []
    for i in 260:
        var counts = fleet.map(rounds)
        if previous!=counts:
            print("FIRE HOST shots ",counts)
            previous = counts
        if counts.any(func(n):return n>1):break
        if counts.all(func(n):return n==1) and ctrl.hands.is_empty():
            await get_tree().create_timer(4.0).timeout
            var ok = fleet.map(rounds)==counts and fleet[0]._mg_belt==29 and fleet[1]._mg_belt==29 \
                and fleet[2].hull_ammo.tows==3 and fleet[3]._mg_belt==199 and fleet[4]._mg_belt==199 \
                and fleet[5].aad.rounds==639 and ctrl.hands.is_empty()
            finish(ok)
            return
        await get_tree().create_timer(0.35).timeout
    print("FIRE HOST incomplete ",fleet.map(rounds)," ammo ",fleet.map(func(v):return v._mg_belt))
    finish(false)

func key(code):
    var event = InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.pressed = true
    game.command._unhandled_input(event)

func click():
    var event = InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    game.command._unhandled_input(event)
    event.pressed = false
    game.command._unhandled_input(event)

func check_client():
    var cmd = game.command
    var ctrl = bw.active.direct_fire
    var tool = ctrl.tool
    for step in 160:
        fleet.clear()
        for i in KINDS.size():
            var pos = ORIGIN+Vector3(i*18,0,0)
            for v in game.vehicles:
                if v.team!=cmd.team or v.kind!=KINDS[i] or v.global_position.distance_to(pos)>4.0:continue
                if v.get_meta(&"bw_unit_id","")!=IDS[i]:continue
                fleet.append(v)
                break
        if fleet.size()==KINDS.size():break
        await get_tree().create_timer(0.2).timeout
    if fleet.size()!=KINDS.size():
        print("FIRE CLIENT missing replicas ",fleet.size())
        finish(false)
        return
    # Pin only the host. A client sees genuine snapshots throughout the test.
    var actors = fleet.duplicate()
    fleet.clear()
    for i in actors.size():
        var v = actors[i]
        cmd.select_units([],[v],false)
        tool.staged_at = clear_target(v,i)
        if not tool.staged_at.is_finite():
            print("FIRE CLIENT no clear target for ",v.label())
            finish(false)
            return
        key(KEY_F)
        var ok = tool.is_open() and tool.manual==(v.kind!=V.LEOPARD) and v.net_puppet
        print("FIRE CLIENT open ",v.label()," ",ok," ",tool.last_word," at ",tool._point())
        if not ok:
            finish(false)
            return
        await get_tree().create_timer(2.5 if i in [2,3,5,6] else 0.6).timeout
        var n = tool.clicks
        click()
        await get_tree().create_timer(6.0 if i in [2,5,6] else 2.5).timeout
        print("FIRE CLIENT click ",v.label()," ",tool.clicks-n," ",tool.last_word)
        if tool.clicks!=n+1 or tool.last_word=="NO GUN":
            finish(false)
            return
        key(KEY_ESCAPE if i%2 else KEY_F)
        if tool.is_open():
            print("FIRE CLIENT failed to close ",v.label())
            finish(false)
            return
    finish(true)

func clear_target(v,i):
    var origin = v.global_position+Vector3.UP*2.0
    if v.kind==V.SAM:origin = v.aad.tracker().global_position
    elif i==2:origin = v._tow_point()
    elif v._mg_muzzle:origin = v._mg_muzzle.global_position
    # Avoid firing through friendly vehicles, terrain or a base. The two
    # lanes near the supply yard are clearer towards the centre of the map.
    var forward = Vector3.BACK if i in [2,3] else Vector3.FORWARD
    for angle in [0,20,-20,45,-45,160,180]:
        var point = v.global_position+forward.rotated(Vector3.UP,deg_to_rad(angle))*50+Vector3.UP*0.8
        if not v._sees_point(origin,point) or HullAim._friendly(v,origin,point,null):continue
        if v.kind==V.LEOPARD and HullAim.why_not(v,point) not in [HullAim.No.OK,HullAim.No.NOT_LAID]:continue
        return point
    return Vector3.INF

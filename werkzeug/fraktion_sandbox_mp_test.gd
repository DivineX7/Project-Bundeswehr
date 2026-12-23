# Two local DefiladeSE instances with separate profiles, --bw-check and --bw-host / --bw-client.
extends Node
var bw
var game
var net
var host
var finished=false
var started=false
var built=false
var client_step=0
var step_at=0
var elapsed=0.0
var extended=false
const PORT=25569

func _mod_init(api):
    var args=OS.get_cmdline_user_args()
    if DisplayServer.get_name()!="headless" or not "--bw-check" in args:return
    host="--bw-host" in args
    if not host and not "--bw-client" in args:return
    process_mode=Node.PROCESS_MODE_ALWAYS
    process_priority=1800
    game=api.get_game()
    bw=api.get_se().get_node("Mod_bw_fraktion")
    net=game.net_game.get_node("NetSession")
    net.closed.connect(func(_reason):_finish(false))
    get_tree().create_timer(480,true,false,true).timeout.connect(_finish.bind(false))
    _connect.call_deferred()

func _connect():
    if host:
        net.host(PORT,false)
    else:
        await get_tree().create_timer(12,true,false,true).timeout
        net.join("127.0.0.1",PORT)

func _finish(ok):
    if finished:return
    finished=true
    print("TEST ", "HOST" if host else "CLIENT", " ", "PASS" if ok else "FAIL", " step ",client_step)
    get_tree().quit(0 if ok else 1)

func _process(dt):
    if not net or finished:return
    # Headless loading on a busy machine can block the main thread longer
    # than ENet's default timeout. Only stretch it on this local test pair.
    if not extended:
        for prop in net.get_script().get_script_property_list():
            var transport=net.get(prop.name)
            if transport is ENetMultiplayerPeer:transport=transport.host
            if transport is ENetConnection:
                for peer in transport.get_peers():
                    if peer.get_state()==ENetPacketPeer.STATE_CONNECTED:
                        peer.set_timeout(64,300000,600000)
                        print("SANDBOX TEST connected")
                        extended=true
    elapsed+=dt
    if elapsed<0.25:return
    elapsed=0
    if host and not started and net.is_host() and net.clients.size()==1:
        started=true
        var battle=AutoBattle.new()
        var counts={"0":[1,1,1],"1":[1,1,1],"groups":{}}
        var groups=bw.sandbox.infantry.groups
        for side in [0,1]:
            battle.set_faction(side,Faction.Kind.BLUE)
            battle.clear(side)
            battle.armies[side].set_hulls(Army.hull_index(Vehicle.Kind.BRADLEY),3)
            var row={}
            var total=0
            for group in groups.values():
                row[group.ID]=1
                total+=group.SIZE
            counts.groups[str(side)]=row
            battle.armies[side].set_men(SoldierClass.Kind.RIFLEMAN,total)
        battle.set_ground(AutoBattle.Map.WINTER,0)
        var cfg=battle.config(false,true)
        cfg.map_seed=81752
        cfg.scale_index=0
        bw.mp.save_sandbox(false,3,counts)
        print("SANDBOX map ",battle.ground," ",cfg.sandbox_ground)
        game._start_match(cfg)
    if not bw.active or not is_instance_valid(game.sandbox) or net.stage!=net.Stage.LIVE:return
    var u=bw.active.wiesel
    if not u or not u.link or client_step==10:return
    if host and net.has_live_clients() and not built:
        # Give the client time to finish replaying the initial world state.
        if client_step==0:
            client_step=1
            step_at=Time.get_ticks_msec()+6000
        if Time.get_ticks_msec()<step_at:return
        built=true
        print("SANDBOX plan ",bw.mp.sandbox_counts())
        if not game.sandbox.auto_place():
            _finish(false)
            return
        await get_tree().create_timer(1.0,true,false,true).timeout
        game.sandbox.start()
    if host and not built:return
    var row=[]
    for sq in game.squads:
        row.append([sq.team,sq.get_meta(&"bw_squad",""),sq.members.map(func(b):return b.body.cls.kind)])
    if Time.get_ticks_msec()>step_at:
        print("SANDBOX squads ",row)
        step_at=Time.get_ticks_msec()+5000
    for side in [0,1]:
        for label in ["Wiesel 1 MK20","Wiesel 1 TOW","Marder 1A3"]:
            if not game.vehicles.any(func(v):return v.team==side and v.label()==label):return
        # This two-player versus fixture always assigns the joiner to side 1.
        # The command layer has no active team during deployment.
        if not host and side!=1:continue
        for group in bw.active.barracks_cards.values():
            if not row.any(func(r):return r[0]==side and r[1]==group.ID and r[2]==group.roster):return
    client_step=10
    print("SANDBOX result ",row)
    get_tree().create_timer(55.0 if host else 3.0,true,false,true).timeout.connect(_finish.bind(true))

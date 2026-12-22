# Two local DefiladeSE instances with separate profiles. Use only in an isolated
# headless copy, with --bw-check --bw-host and --bw-check --bw-client.
extends Node
var bw
var game
var net
var host
var finished=false
var started=false
var built=false
var selected=false
var client_step=0
var step_at=0
var elapsed=0.0
var extended=false
const PORT=25179

func _mod_init(api):
    var args=OS.get_cmdline_user_args()
    if DisplayServer.get_name()!="headless" or not "--bw-check" in args:return
    host="--bw-host" in args
    if not host and not "--bw-client" in args:return
    process_mode=Node.PROCESS_MODE_ALWAYS
    # Read the final frame after the real sidebar and the faction (1100).
    process_priority=1800
    game=api.get_game()
    bw=api.get_se().get_node("Mod_bw_fraktion")
    net=game.net_game.get_node("NetSession")
    get_tree().create_timer(350,true,false,true).timeout.connect(_finish.bind(false))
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
                        peer.set_timeout(64,120000,240000)
                        print("JAEGER TEST connected")
                        extended=true
    elapsed+=dt
    if elapsed<0.25 and not (selected and client_step==0):return
    elapsed=0
    if host and not started and net.is_host() and net.clients.size()==1:
        started=true
        bw.mp.direct=3
        var cfg=MatchConfig.new()
        cfg.mode=MatchConfig.Mode.RTS
        cfg.factions[0]=Faction.Kind.BLUE
        cfg.factions[1]=Faction.Kind.BLUE
        cfg.map_seed=81752
        cfg.versus=true
        cfg.rts_supply=5000
        cfg.rts_enemy_general=false
        game._start_match(cfg)
    if not bw.active or not is_instance_valid(game.command) or not is_instance_valid(game.supply):return
    var u=bw.active.wiesel
    if not u or not u.link or net.stage!=net.Stage.LIVE:return
    var now=Time.get_ticks_msec()
    if host and net.has_live_clients() and not built:
        built=true
        var peer=net.clients.keys()[0]
        var team=game.net_game.team_of_peer(peer)
        var owner=game.net_game.force_of_peer(peer)
        for truck in game.vehicles:
            if truck.team!=team:continue
            var at=truck.global_position+Vector3(8,0,0)
            var site=game.supply.build_facility(at,team,Facility.Kind.BARRACKS)
            if not site:
                _finish(false)
                return
            site.built=true
            site.force=owner
            game.supply.credit_men(team,18,owner)
            print("BARRACKS ",team," ",owner," ",site.global_position)
            break
    var j=bw.active.jaeger
    if not j:return
    if host:
        for site in game.supply.facilities:
            if site.kind!=Facility.Kind.BARRACKS or site.queue.is_empty():continue
            if site.queue.size()==1 and client_step==0:
                print("JAEGER HOST QUEUE ",site.queue_paid," ",site.queue_force)
                if site.queue_paid[0]!=Vector2(390,9):
                    _finish(false)
                    return
                client_step=1
            elif site.queue.size()==1 and client_step==-1:
                site.tick(site.cycle_time()+.1)
                client_step=2
        if client_step==1 and not game.supply.facilities.any(func(f):return f.kind==Facility.Kind.BARRACKS and not f.queue.is_empty()):
            if game.squads.any(func(sq):return j.artwork.matches_squad(sq,false)):
                _finish(false)
                return
            print("JAEGER HOST CANCEL")
            client_step=-1
    elif client_step<2:
        var bar=game.command._rts_sidebar
        if not is_instance_valid(bar):return
        if not selected:
            selected=true
            bar._select_category(RtsSidebar.CAT_INFANTRY)
            return
        var c=j.card
        if not is_instance_valid(c):return
        if client_step==0 and not c.disabled:
            print("JAEGER CLIENT BUY ",c.label," ",c.cost," ",c.men)
            c.pressed.emit()
            step_at=now+2000
            client_step=1
        elif client_step==-1 and now>=step_at and c.queued_count==0 and not c.disabled:
            c.pressed.emit()
            client_step=2
        elif client_step==1:
            if now>=step_at:
                for f in game.supply.facilities:
                    if f.kind==Facility.Kind.BARRACKS:print("JAEGER CLIENT SITE ",f.queue," ",f.queue_paid," ",c.queued_count)
                step_at=now+5000
            if c.queued_count==1:
                print("JAEGER CLIENT CANCEL ",c.queued_count)
                c.cancel_pressed.emit()
                client_step=-1
                step_at=now+1200
    if client_step!=2:return
    if now>=step_at:
        print("JAEGER SQUADS ",game.squads.map(func(sq):return sq.members.size())," ",game.soldiers.map(func(s):return s.cls.kind))
    for sq in game.squads:
        if not is_instance_valid(sq) or sq.members.size()!=9:continue
        var kinds=sq.members.map(func(b):return b.body.cls.kind)
        if not SoldierClass.Kind.LMG in kinds:continue
        if now>=step_at:
            print("JAEGER REPLICA ",kinds," ",sq.get_meta("made_kinds",[])," ",j.artwork.matches_squad(sq,not host)," ",bw.active.uniform.snipers.size()," ",bw.active.uniform.pzf_slots.size())
            step_at=now+2500
        if not j.artwork.matches_squad(sq,not host) or not SoldierClass.Kind.MARKSMAN in kinds or bw.active.uniform.snipers.is_empty() or bw.active.uniform.pzf_slots.is_empty():continue
        client_step=3
        get_tree().create_timer(15.0 if host else 2.0,true,false,true).timeout.connect(_finish.bind(true))
        return
    if now>=step_at:step_at=now+2500

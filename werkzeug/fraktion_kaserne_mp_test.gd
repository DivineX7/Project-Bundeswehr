# Two local DefiladeSE test profiles. Use --bw-check with --bw-host or --bw-client.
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
const PORT=25567
var index=0
var waiting=false
var site_ref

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
    get_tree().create_timer(550,true,false,true).timeout.connect(_finish.bind(false))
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
                        print("BARRACKS TEST connected")
                        extended=true
    elapsed+=dt
    if elapsed<.12:return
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
            site_ref=site
            site.built=true
            site.force=owner
            game.supply.credit_men(team,18,owner)
            print("BARRACKS ",team," ",owner," ",site.global_position)
            break
    var groups=bw.active.barracks_cards.values()
    var cmd=game.command
    if index==groups.size():
        if waiting:return
        if host:
            waiting=true
            get_tree().create_timer(30,true,false,true).timeout.connect(_finish.bind(true))
            return
        var hud=cmd._unit_marks
        hud._refresh()
        for g in groups:g.sync_marks(cmd)
        for g in groups:
            if not hud.ours.any(func(e):return e.fig==g.FIG and e.sq.get_meta(&"bw_squad","")==g.ID):return
        print("BARRACKS marks ",hud.ours.map(func(e):return e.fig))
        _finish(true)
        return
    var group=groups[index]
    if host:
        if not is_instance_valid(site_ref):return
        var f=site_ref
        if f.queue.is_empty():
            if client_step==1:
                print("BARRACKS cancelled ",group.ID)
                client_step=2
            return
        if f.queue.size()!=1 or f.queue_paid[0]!=Vector2(group.PRICE,group.SIZE):
            _finish(false)
            return
        if client_step==0:
            print("BARRACKS paid ",group.ID," ",f.queue_paid)
            client_step=1
        elif client_step==2:
            f.tick(f.cycle_time()+.1)
            var squad=game.squads.back()
            if squad.get_meta(&"bw_squad","")!=group.ID or squad.members.map(func(b):return b.body.cls.kind)!=group.roster:
                _finish(false)
                return
            print("BARRACKS delivered ",group.ID)
            game.supply.credit_men(f.team,group.SIZE,f.force)
            index+=1
            client_step=0
        return
    var bar=cmd._rts_sidebar
    if not is_instance_valid(bar):return
    if not selected:
        selected=true
        bar._select_category(RtsSidebar.CAT_INFANTRY)
        return
    if not is_instance_valid(group.card):return
    var c=group.card
    if client_step==0 and not c.disabled:
        c.pressed.emit()
        step_at=now
        client_step=1
    elif client_step==1 and c.queued_count==1 and now>step_at+900:
        bar._refresh_cards()
        var native=bar._cards[group.native_tool]
        print("BARRACKS client ",group.ID," counts ",c.queued_count," ",native.queued_count," ",bar._queue_state(group.native_tool))
        if native.queued_count or native.running or bar._queue_state(group.native_tool).count:
            _finish(false)
            return
        c.cancel_pressed.emit()
        client_step=2
        step_at=now
    elif client_step==2 and now>step_at+900 and not c.disabled and c.queued_count==0:
        c.pressed.emit()
        client_step=3
        step_at=now
    elif client_step==3:
        if now>step_at+4000:
            print("BARRACKS replicas ",game.squads.map(func(q):return [q.get_meta(&"bw_squad",""),q.members.size()])," ",u.link.barracks.members)
            step_at=now
        for squad in game.squads:
            if not is_instance_valid(squad) or squad.get_meta(&"bw_squad","")!=group.ID:continue
            if squad.members.size()!=group.SIZE or c.queued_count!=0:continue
            if group==bw.active.jaeger and (bw.active.uniform.snipers.is_empty() or bw.active.uniform.pzf_slots.is_empty()):continue
            index+=1
            client_step=0
            return

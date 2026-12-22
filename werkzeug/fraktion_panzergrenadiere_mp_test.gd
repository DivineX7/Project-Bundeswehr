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
const PORT=25372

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
    get_tree().create_timer(260,true,false,true).timeout.connect(_finish.bind(false))
    _connect.call_deferred()

func _connect():
    if host:
        net.host(PORT,false)
        print("PG HOST READY ",net.is_host())
        var f=FileAccess.open(OS.get_executable_path().get_base_dir().path_join("pg-host-ready"),FileAccess.WRITE)
        f.store_line("ready")
        f.close()
    else:
        while not FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join("pg-host-ready")):
            await get_tree().create_timer(0.5,true,false,true).timeout
        await get_tree().create_timer(3,true,false,true).timeout
        print("PG CLIENT JOIN")
        net.join("127.0.0.1",PORT)

func _finish(ok):
    if finished:return
    finished=true
    ok=ok and client_step==3
    print("PG MP ", "HOST" if host else "CLIENT", " ", "PASS" if ok else "FAIL", " step ",client_step)
    get_tree().quit(0 if ok else 1)

func _process(dt):
    if not net or finished:return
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
            built=true
            print("PG BARRACKS ",team," ",owner," ",site.global_position)
            break
    var pg=bw.active.barracks_cards.get("bw_panzergrenadiere")
    if not pg:return
    var cmd=game.command
    if host:
        if client_step==2 and bw.active.uniform.pzf_slots.size()==4:
            print("PG Host PZF ",bw.active.uniform.pzf_slots.size())
            client_step=3
        for site in game.supply.facilities:
            if site.kind!=Facility.Kind.BARRACKS or site.queue.is_empty():continue
            if site.queue.size()==2 and client_step==0:
                print("PG HOST QUEUE ",site.queue," ",site.queue_paid," ",site.queue_force)
                if site.queue_paid[0].x!=300 or site.queue_paid[1].x!=135 or site.queue_paid[0].y!=6 or site.queue_paid[1].y!=6:
                    _finish(false)
                    return
                client_step=1
            elif site.queue.size()==1 and client_step==1:
                if site.queue_paid[0].x!=300:
                    _finish(false)
                    return
                print("PG HOST CANCEL ",site.queue_paid)
                client_step=2
                site.tick(site.cycle_time()+0.1)
                print("PG HOST ROSTER ",game.squads.back().get_meta("made_kinds",[]))
                var roles=game.squads.back().get_meta("made_kinds",[])
                get_tree().create_timer(12,true,false,true).timeout.connect(_finish.bind(pg.artwork.matches(roles)))
        return
    var bar=cmd._rts_sidebar
    if not is_instance_valid(bar):return
    if not selected:
        selected=true
        bar._select_category(RtsSidebar.CAT_INFANTRY)
        return
    var card=pg.card
    var guard=bw.active.guard.card
    if not is_instance_valid(card) or not is_instance_valid(guard):return
    if client_step==0 and not card.disabled:
        print("PG CLIENT CARD ",card.label," ",card.cost," ",card.men)
        if card.cost!=300 or card.men!=6:
            _finish(false)
            return
        card.pressed.emit()
        guard.pressed.emit()
        client_step=1
        step_at=now
    elif client_step==1:
        if now>step_at+6500 or (card.queued_count==1 and guard.queued_count==1):
            print("PG CLIENT COUNTS ",card.queued_count," ",guard.queued_count," ",cmd.queue_state(CommandLayer.Tool.SQ_SAPPERS))
            for site in game.supply.facilities:
                if site.kind==Facility.Kind.BARRACKS:print("PG CLIENT QUEUE ",site.queue," ",site.queue_paid," ",site.queue_force)
            if card.queued_count!=1 or guard.queued_count!=1 or cmd.queue_state(CommandLayer.Tool.SQ_SAPPERS).count!=0:
                _finish(false)
                return
            guard.cancel_pressed.emit()
            client_step=2
            step_at=now
    elif client_step==2 and now>step_at+3000:
        print("PG Client PZF ",bw.active.uniform.pzf_slots.size()," ",bw.active.uniform.reserve_slots.size())
        client_step=3
        _finish(cmd._unit_marks.ours.any(func(r):return r.fig==pg.FIG) and bw.active.uniform.pzf_slots.size()==4 and card.queued_count==0 and guard.queued_count==0)

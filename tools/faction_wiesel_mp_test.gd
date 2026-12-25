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
var card_frames=0
var art_ok=true
var client_step=0
var step_at=0
var elapsed=0.0
var connected=false
const PORT=24995
const MK="bw_wiesel_mk20"
const TOW="bw_wiesel_tow"
const MK_STATES=[
    [30,370,false], [29,370,false], [0,370,true], [30,340,false],
    [10,0,false], [0,0,false], [30,370,false]
]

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
    var connection=api.load_script("mp_pair.gd").new()
    add_child(connection)
    connection.start(net,host,PORT)

func _finish(ok):
    if finished:return
    finished=true
    print("TEST ", "HOST" if host else "CLIENT", " ", "PASS" if ok else "FAIL", " step ",client_step)
    get_tree().quit(0 if ok else 1)

func check_card(v, title, expected=null):
    var cmd=game.command
    var panel=cmd._dossier
    cmd.select_units([],[v],false)
    # Headless has no visible HUD. Let the game gather the actual selection
    # and rebuild the card after the faction's last tick.
    panel._gather()
    if panel._hulls != [v]:return false
    panel._refresh_hull()
    var vm=panel._hull_card.vm
    var arms=vm.get("arms",[])
    if vm.get("name")!=title or arms.size()!=1 or vm.get("id")!=v.get_instance_id():return false
    var row=arms[0]
    if title=="Wiesel 1 TOW":
        print("CLIENT HUD ",title," ",row)
        var label="TOW  %d s" % expected if expected else "TOW"
        return row.word==label and row.n==v.hull_ammo.tows and row.max==4 and v._mg_belt==0
    var word="20 mm  %d + %d" % [expected[0],expected[1]]
    if row.word!=word or row.arm!=1 or row.changing!=expected[2]:return false
    if not is_equal_approx(row.frac,expected[0]/30.0):return false
    print("CLIENT HUD ",title," ",row," native=",v._mg_belt,"+",v.hull_ammo.stow)
    return true

func host_ammo(mk,tow):
    # Keep automatic targeting and depot service out of the controlled steps.
    mk.process_mode=Node.PROCESS_MODE_DISABLED
    mk.hull_ammo.auto=false
    tow.process_mode=Node.PROCESS_MODE_DISABLED
    tow.hull_ammo.auto=false
    for i in MK_STATES.size():
        var state=MK_STATES[i]
        if i==1:
            tow.hull_ammo.tows=2
            tow._tow_t=12.5
            if tow.tow_reload_seconds()!=13:return false
            mk._ifv_fire(mk.global_position+Vector3.FORWARD*50.0)
        elif i>1:
            mk._mg_belt=state[0]
            mk.hull_ammo.stow=state[1]
            mk._mg_reload=2.0 if state[2] else 0.0
        var actual=[mk._mg_belt,mk.hull_ammo.stow,mk._mg_reload>0]
        print("HOST MK20 ",i," ",actual)
        if actual!=state:return false
        await get_tree().create_timer(4.0 if i==0 else 2.0,true,false,true).timeout
    return true

func client_ammo(mk,tow):
    if not check_card(tow,"Wiesel 1 TOW"):return false
    for i in MK_STATES.size():
        var matched=false
        for attempt in 80:
            if check_card(mk,"Wiesel 1 MK20",MK_STATES[i]):
                matched=true
                break
            await get_tree().create_timer(0.1,true,false,true).timeout
        if not matched:
            print("Wrong MK20 state ",i," expected ",MK_STATES[i]," got ",game.command._dossier._hull_card.vm.get("arms"))
            return false
    return tow.hull_ammo.tows==2 and check_card(tow,"Wiesel 1 TOW",13)

func _process(dt):
    if not net or finished:return
    # As in the barracks test, allow the two local processes to load the map.
    if not connected:
        for prop in net.get_script().get_script_property_list():
            var transport=net.get(prop.name)
            if transport is ENetMultiplayerPeer:transport=transport.host
            if transport is ENetConnection:
                for peer in transport.get_peers():
                    if peer.get_state()==ENetPacketPeer.STATE_CONNECTED:
                        peer.set_timeout(64,120000,240000)
                        connected=true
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
            var site=game.supply.build_facility(at,team,Facility.Kind.FACTORY)
            if not site:
                _finish(false)
                return
            site.built=true
            site.force=owner
            print("FACTORY ",team," ",owner," ",site.global_position)
            break
    if host:
        for site in game.supply.facilities:
            if site.kind!=Facility.Kind.FACTORY or site.queue.is_empty():continue
            if site.queue.size()==3 and client_step==0:
                if Array(site.queue)!=[u.rules.ORDERS[MK],u.rules.ORDERS[TOW],u.rules.ORDERS[MK]]:
                    _finish(false)
                    return
                print("QUEUE ON HOST ",site.queue," ",site.queue_force)
                client_step=1
            elif site.queue.size()==2 and client_step==1:
                # A completed first order also shortens the queue, but
                # would leave TOW first. Only accept the actual cancellation.
                if Array(site.queue)!=[u.rules.ORDERS[MK],u.rules.ORDERS[TOW]]:
                    _finish(false)
                    return
                print("CANCEL ON HOST ",site.queue)
                client_step=2
            if client_step==2:site.tick(site.cycle_time()+0.1)
    var mk=[]
    var tow=[]
    for v in game.vehicles:
        if v.get_meta(&"bw_unit_id","")==MK:mk.append(v)
        if v.get_meta(&"bw_unit_id","")==TOW:tow.append(v)
    if mk.size()>1 or tow.size()>1:
        _finish(false)
        return
    if mk.size()==1 and tow.size()==1:
        if client_step==10:return
        if client_step!=(2 if host else 3):
            _finish(false)
            return
        client_step=10
        print("RESULT ",game.net_game.id_of(mk[0])," ",game.net_game.id_of(tow[0])," ",mk[0].hp," ",tow[0].hp," ",tow[0].hull_ammo.tows)
        var ok=art_ok and mk[0].label()=="Wiesel 1 MK20" and tow[0].label()=="Wiesel 1 TOW" and not mk[0].bay and not tow[0].bay and mk[0].hp==65 and tow[0].hp==65 and tow[0].hull_ammo.tows==4
        ok=ok and not mk[0].crates and not tow[0].crates
        if host:
            var passed=await host_ammo(mk[0],tow[0])
            get_tree().create_timer(7.0,true,false,true).timeout.connect(_finish.bind(ok and passed))
        else:
            var passed=await client_ammo(mk[0],tow[0])
            _finish(ok and passed)
        return
    if host or now<step_at:return
    var bar=game.command._rts_sidebar
    if not is_instance_valid(bar):return
    if not selected:
        selected=true
        bar._select_category(RtsSidebar.CAT_VEHICLES)
        return
    if not u.buttons.has(MK) or not u.buttons.has(TOW):return
    var card=u.buttons[MK]
    var launcher=u.buttons[TOW]
    if client_step==0:
        var anchor=bar._cards[CommandLayer.Tool.BRADLEY]
        card_frames+=1
        if card_frames==1:print("CHECK CARDS ",card.label," ",launcher.label," ",card.cost," ",launcher.cost," ",card.men," ",launcher.men," ",card.why)
        for tool in [CommandLayer.Tool.LEOPARD,CommandLayer.Tool.AMMO_TRUCK,CommandLayer.Tool.SAM,CommandLayer.Tool.EXCAVATOR]:
            var c=bar._cards[tool]
            var tex=bw.active.fleet.cards.icon(tool)
            if card_frames==1:print("CHECK ART ",c.label," ",c.texture==tex," ",c._image.texture==tex)
            if not tex or c._image.texture!=tex or c.texture!=tex or c.label!=bw.active.fleet.cards.title(tool):
                print("ART FAILURE ",card_frames," ",tool," ",c.label," ",c.texture," ",tex)
                art_ok=false
        if card_frames<30:return
        print("CHECK STABLE ",card_frames," ",art_ok)
        if card.get_index()!=anchor.get_index()+1 or launcher.get_index()!=card.get_index()+1 or card.cost!=350 or launcher.cost!=500 or not card._image.texture or card._image.texture==launcher._image.texture:
            _finish(false)
            return
        client_step=1
    if client_step==1 and not card.disabled and not launcher.disabled:
        card.pressed.emit()
        launcher.pressed.emit()
        card.pressed.emit()
        client_step=2
    elif client_step==2 and card.queued_count==2 and launcher.queued_count==1:
        print("QUEUE ON CLIENT ",card.queued_count," ",launcher.queued_count)
        var click=InputEventMouseButton.new()
        click.button_index=MOUSE_BUTTON_RIGHT
        click.pressed=true
        card._gui_input(click)
        client_step=3
    else:return
    print("ORDER STEP ",client_step)
    step_at=now+600

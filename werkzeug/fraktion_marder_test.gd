extends Node

# Isolated RTS match. Exercise the real sidebar, factory payment and vehicle.
var failures := 0

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    get_tree().create_timer(160.0,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred(api)

func expect(ok,what):
    if not ok:
        failures+=1
        print("MARDER FAIL ",what)

func vehicle(g,kind,side):
    var v=Vehicle.new()
    g.add_child(v)
    v.setup(g,kind,side,Vector3.ZERO,Vector3.FORWARD)
    return v

func check(api):
    var g=api.get_game()
    var bw=api.get_se().get_node("Mod_bw_fraktion")
    var cfg=MatchConfig.new()
    cfg.mode=MatchConfig.Mode.RTS
    cfg.factions[0]=Faction.Kind.BLUE
    cfg.factions[1]=Faction.Kind.BLUE
    cfg.map_seed=81752
    cfg.rts_supply=5000
    cfg.rts_enemy_general=false
    bw.pending=0
    g._start_match(cfg)
    for i in 200:
        await get_tree().create_timer(0.25,true,false,true).timeout
        if bw.active and bw.active.fleet and is_instance_valid(g.supply) and g.command._rts_sidebar:break
    if not bw.active:
        print("MARDER FAIL faction setup")
        get_tree().quit(1)
        return
    get_tree().paused=false
    await get_tree().create_timer(3.0,true,false,true).timeout
    var cmd=g.command
    var net=g.supply
    var owner=cmd.force
    var at=cmd._nearest_own_base()+Vector3(26,0,10)
    var f=Facility.new()
    net.add_child(f)
    f.host=Facility.host_for(g,at,0,Facility.NEAR_BASE,owner)
    f.setup(g,net,0,Facility.Kind.FACTORY,at)
    net.facilities.append(f)
    if not f.produced.is_connected(net._on_produced):f.produced.connect(net._on_produced)
    f.built=true
    f.force=owner
    var bar=cmd._rts_sidebar
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(1).timeout
    var tool=CommandLayer.Tool.BRADLEY
    var card=bar._cards[tool]
    print("MARDER initial ",card.label," ",card.cost," factor ",net.price_factor(0))
    expect(card.cost==750 and card.label=="MARDER 1A3","initial card")
    bar._refresh(true)
    await get_tree().create_timer(0.35,true,false,true).timeout
    card=bar._cards[tool]
    expect(card.cost==750 and card.men==3 and cmd.price_of(tool)==750,"refreshed card")
    expect(net.unit_price(0,tool)==750 and net.unit_price(1,tool)==roundi(842*net.price_factor(1)),"team prices")
    var before=net.balance(0,owner)
    var count=g.vehicles.size()
    card.pressed.emit()
    print("MARDER spent ",before-net.balance(0,owner)," queue ",f.queue," paid ",f.queue_paid)
    expect(before-net.balance(0,owner)==750,"factory payment")
    f.tick(f.cycle_time()+0.1)
    if g.vehicles.size()!=count+1:
        print("MARDER FAIL delivery ",card.why)
        get_tree().quit(1)
        return
    var v=g.vehicles.back()
    var blue=vehicle(g,Vehicle.Kind.BRADLEY,1)
    await get_tree().create_timer(0.8,true,false,true).timeout
    print("MARDER stats ",[v.label(),v.hp,v.max_hp(),v.top_speed(),v.weapon_range(),v.hull_reach(),v.bay.free_seats(),v.men_paid])
    expect(v.label()=="Marder 1A3" and v.hp==400 and v.max_hp()==400 and v.top_speed()==5.8,"chassis")
    expect(v.weapon_range()==110 and v.hull_reach()==110 and v.bay.free_seats()==14 and v.men_paid==3,"range and seats")
    expect(v._mg_belt+v.hull_ammo.stow==420 and v.hull_ammo.tows==3 and v.bw_belt+v.bw_spare==1000,"ammunition")
    print("MARDER stock Bradley ",[blue.get_script()==Vehicle,blue.label(),blue.max_hp(),blue.top_speed(),blue.weapon_range()])
    expect(blue.get_script()==Vehicle and blue.max_hp()==300 and is_equal_approx(blue.top_speed(),5.28) and is_equal_approx(blue.weapon_range(),115.2),"stock Bradley")
    v.hp=200.0
    bw.active.vehicle._restore(v.get_instance_id(),false)
    expect(v.max_hp()==300 and is_equal_approx(v.hp,150.0),"restore damaged Bradley")
    bw.active._fit(v)
    expect(v.max_hp()==400 and is_equal_approx(v.hp,200.0),"refit damaged Marder")
    var origin=v.global_position
    var shots=v._mg_rounds
    var missiles=v.tows_fired
    v._ifv_fire(origin+Vector3.FORWARD*111)
    v._fire_tow(origin+Vector3.FORWARD*181)
    expect(v._mg_rounds==shots and v.tows_fired==missiles,"out of range")
    v._ifv_fire(origin+Vector3.FORWARD*110)
    v._fire_tow(origin+Vector3.FORWARD*180)
    print("MARDER boundary shots ",v._mg_rounds-shots," missiles ",v.tows_fired-missiles," cooldowns ",v._mg_cd," ",v._tow_t)
    expect(v._mg_rounds==shots+1 and v.tows_fired==missiles+1,"maximum range")
    blue.queue_free()
    print("MARDER checks complete, failures ",failures)
    get_tree().quit(0 if failures==0 else 1)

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
        print("PAT FAIL ",what)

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
        print("PAT FAIL faction setup")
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
    var tool=CommandLayer.Tool.STRYKER
    bar._refresh(true)
    await get_tree().create_timer(0.35,true,false,true).timeout
    var card=bar._cards[tool]
    var price=roundi(490*net.price_factor(0))
    expect(bw.active.catalog.prices[tool]==490,"base price")
    print("PAT price ",price," net ",net.unit_price(0,tool)," card ",card.cost," cmd ",cmd.price_of(tool)," label ",card.label," why ",card.why)
    expect(card.cost==price and card.men==3 and card.label=="PATRIA 6X6","production card")
    expect(net.unit_price(0,tool)==price and net.unit_price(1,tool)==roundi(430*net.price_factor(1)),"team prices")
    print("PAT factory ",f.built," ",f.supplied()," force ",owner," base ",at," balance ",net.balance(0,owner))
    var before=net.balance(0,owner)
    var count=g.vehicles.size()
    expect(cmd._buy_unit_now(tool,false,false),"place order")
    print("PAT spent ",before-net.balance(0,owner)," queue ",f.queue," paid ",f.queue_paid)
    expect(before-net.balance(0,owner)==price,"payment")
    f.tick(f.cycle_time()+0.1)
    expect(g.vehicles.size()==count+1,"factory delivery")
    var v=g.vehicles.back() if g.vehicles.size()>count else vehicle(g,Vehicle.Kind.STRYKER,0)
    var blue=vehicle(g,Vehicle.Kind.STRYKER,1)
    # Both armies are BLUE. setup() would resolve a requested BTR to a Stryker.
    var btr=Vehicle.new()
    btr.game=g
    btr.team=1
    btr.kind=Vehicle.Kind.BTR
    btr.process_mode=Node.PROCESS_MODE_DISABLED
    g.add_child(btr)
    btr._build_visual()
    await get_tree().create_timer(0.8,true,false,true).timeout
    inspect_vehicle(v)
    var fleet=bw.active.fleet
    expect(blue.get_script()==Vehicle and blue.max_hp()==300 and blue.top_speed()==6.0 and blue.weapon_range()==92,"M1130 chassis")
    expect(blue.apc_gun.spec.damage==40 and blue._mg_cls.spread==1.15 and blue._mg_iv==0.109,"M1130 gun")
    print("PAT stock ",blue.kind," BTR ",btr.kind," range ",btr.apc_gun.spec.reach," damage ",btr.apc_gun.spec.damage)
    expect(btr.get_script()==Vehicle and btr.apc_gun.spec.reach==98 and btr.apc_gun.spec.damage==62,"BTR")
    v.hp=250.0
    fleet._remove(v.get_instance_id())
    expect(v.get_script()==Vehicle and v.max_hp()==300 and is_equal_approx(v.hp,200.0),"restore damaged hull")
    expect(v._mg_cls.damage==40 and v.apc_gun.spec.reach==92 and v._mg_iv==0.109,"restore gun")
    fleet.fit(v)
    expect(is_equal_approx(v.hp,250.0),"refit preserves damage")
    for unit in [blue,btr]:unit.queue_free()
    print("PAT checks complete, failures ",failures)
    get_tree().quit(0 if failures==0 else 1)

func inspect_vehicle(v):
    var gun=v.apc_gun.spec
    print("PAT vehicle ",[v.hp,v.max_hp(),v.top_speed(),v.weapon_range(),v.hull_reach(),v.bay.free_seats(),v._mg_reach,v._mg_iv,v._mg_cls.damage,v._mg_cls.spread]," gun ",gun)
    expect(v.hp==375 and v.max_hp()==375 and v.top_speed()==6.3,"Patria chassis")
    expect(v.weapon_range()==100 and v.hull_reach()==100 and v._mg_reach==100,"range")
    expect(v.bay.free_seats()==16 and v._mg_belt==200 and v._mg_rl==8.2,"seats, belt and reload")
    expect(gun.reach==100 and gun.damage==45 and gun.spread==0.85 and gun.interval==0.1,"station")
    expect(v._mg_cls.damage==45 and v._mg_cls.spread==0.85 and v._mg_cls.fire_interval==0.1 and v._mg_iv==0.1,"automatic MG")

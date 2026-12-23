# DefiladeSE probe for a separate, headless install with isolated APPDATA.
extends Node
var g
var service
var bw
func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    service=api
    get_tree().create_timer(160.0,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred()

func check():
    g=service.get_game()
    bw=service.get_se().get_node("Mod_bw_fraktion")
    var cfg=MatchConfig.new()
    cfg.mode=MatchConfig.Mode.RTS
    cfg.factions[0]=Faction.Kind.BLUE
    cfg.map_seed=81752
    cfg.rts_supply=5000
    cfg.rts_enemy_general=false
    bw.pending=0
    g._start_match(cfg)
    for i in 200:
        await get_tree().create_timer(0.25,true,false,true).timeout
        if bw.active and bw.active.fleet and is_instance_valid(g.supply):
            get_tree().paused=false
            await get_tree().create_timer(3.0,true,false,true).timeout
            var cmd=g.command
            var net=g.supply
            var owner=cmd.force
            var base=cmd._nearest_own_base()
            var at=base+Vector3(26,0,10)
            # Skip building placement. Keep real facility orders, production and exit lane.
            var f=Facility.new()
            net.add_child(f)
            f.host=Facility.host_for(g,at,0,Facility.NEAR_BASE,owner)
            f.setup(g,net,0,Facility.Kind.FACTORY,at)
            net.facilities.append(f)
            if not f.produced.is_connected(net._on_produced):f.produced.connect(net._on_produced)
            f.built=true
            f.force=owner
            cmd._rts_sidebar._select_category(RtsSidebar.CAT_VEHICLES)
            await get_tree().create_timer(1).timeout
            var u=bw.active.wiesel
            var mk=u.buttons["bw_wiesel_mk20"]
            var tow=u.buttons["bw_wiesel_tow"]
            if mk.cost!=350 or tow.cost!=500 or mk.men!=2 or tow.men!=2:break
            var regular=Vehicle.Kind.BRADLEY
            var a=u.rules.ORDERS.bw_wiesel_mk20
            var b=u.rules.ORDERS.bw_wiesel_tow
            var click=InputEventMouseButton.new()
            click.button_index=MOUSE_BUTTON_RIGHT
            click.pressed=true
            # The opening reserve exceeds men_max. Test refunds below the cap.
            var excess=ceili(net.men(0,owner)-net.men_max(0,owner))
            if excess>0:net.spend_men(0,excess,owner)
            var balance=net.balance(0,owner)
            var men=net.men(0,owner)
            mk.pressed.emit()
            u._refresh_cards(g)
            print("FIRST ",f.queue," ",f.queue_force," ",f.queue_paid)
            if mk.queued_count!=1 or net.balance(0,owner)!=balance-mk.cost or net.men(0,owner)!=men-2:break
            mk._gui_input(click)
            if not f.queue.is_empty() or net.balance(0,owner)!=balance or net.men(0,owner)!=men:break
            print("REFUND OK")
            if not cmd._buy_unit_now(CommandLayer.Tool.BRADLEY,false,false):break
            mk.pressed.emit()
            tow.pressed.emit()
            mk.pressed.emit()
            u._refresh_cards(g)
            print("MIXED ",f.queue," ",f.queue_paid," ",mk.queued_count," ",tow.queued_count)
            if Array(f.queue)!=[regular,a,b,a] or mk.queued_count!=2 or tow.queued_count!=1:break
            if u.rules.state(g,"bw_wiesel_mk20").rate!=0.0 or u.rules.state(g,"bw_wiesel_tow").rate!=0.0:break
            if f.queue_paid[1].x!=350 or f.queue_paid[2].x!=500 or f.queue_paid[3].x!=350:break
            mk._gui_input(click)
            if Array(f.queue)!=[regular,a,b]:break
            if not cmd._buy_unit_now(CommandLayer.Tool.BRADLEY,false,false):break
            if Array(f.queue)!=[regular,a,b,regular]:break
            var before=net.balance(0,owner)
            if balance-before!=2*750+350+500:break
            var size=g.vehicles.size()
            var output=[]
            for step in 4:
                if step in [1,2]:
                    var id="bw_wiesel_mk20" if step==1 else "bw_wiesel_tow"
                    var initial=u.rules.state(g,id)
                    f.tick(0.15)
                    var current=u.rules.state(g,id)
                    print("WIESEL PROGRESS ",id," cycle ",f.cycle_time()," rate ",initial.rate," actual ",current.progress-initial.progress)
                    if not initial.running or initial.rate<=0.0 or not is_equal_approx(current.progress-initial.progress,initial.rate*0.15):break
                f.tick(f.cycle_time()+0.1)
                if g.vehicles.size()!=size+step+1:
                    print("BLOCKED ",f.queue," ",f.progress()," ",f.departure_active())
                    break
                var hull=g.vehicles.back()
                # Clear the exit without waiting for a full driving animation.
                hull.global_position+=Vector3(40,0,10*step)
                f._departures.clear()
                print("DELIVERY ",hull.get_meta(&"bw_unit_id","marder")," ",hull.force," ",hull.men_paid," ",f.queue)
                if hull.force!=owner or hull.men_paid!=[3,2,2,3][step]:break
                output.append(hull.get_meta(&"bw_unit_id","marder"))
            if output!=["marder","bw_wiesel_mk20","bw_wiesel_tow","marder"] or not f.queue.is_empty() or net.balance(0,owner)!=before:break
            print("WIESEL QUEUE PASS")
            get_tree().quit()
            return
    get_tree().quit(1)

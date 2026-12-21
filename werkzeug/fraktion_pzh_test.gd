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
    cfg.rts_supply=5000
    cfg.rts_enemy_general=false
    bw.pending=0
    g._start_match(cfg)
    for i in 200:
        await get_tree().create_timer(0.25,true,false,true).timeout
        if bw.active and bw.active.fleet and is_instance_valid(g.supply):
            var v=Vehicle.new()
            v.process_mode=Node.PROCESS_MODE_DISABLED
            g.add_child(v)
            v.setup(g,Vehicle.Kind.ARTILLERY,0,Vector3.ZERO,Vector3.FORWARD)
            bw.active._fit(v)
            var fleet=bw.active.fleet
            var id=v.get_instance_id()
            var gun=v.launcher
            var p=fleet.parts[Vehicle.Kind.ARTILLERY]
            var r=p.rigs.get(id,{})
            print("PZH FIT ",r.keys()," ",gun.reach_max())
            if not r.has("internal") or r.internal!=gun.crew or gun.reach_max()!=650.0:
                print("PZH FAIL")
                break
            gun.crew.deploy(0.0)
            for n in 10:
                gun.crew.tick(0.25)
                await get_tree().physics_frame
            var outside=gun.crew.men.filter(func(man): return is_instance_valid(man)).size()
            print("PZH DEPLOYED ",gun.crew.deployed()," OUTSIDE ",outside," LOADED ",gun.crew.loaded," DIRECT ",r.has("direct"))
            var ok=outside==0 and gun.crew.deployed() and gun.crew.loaded and r.has("direct")
            gun.crew.pack()
            var native=r.native_team
            fleet._remove(id)
            print("PZH RESTORE ",gun.crew==native," RANGE ",gun.reach_max())
            if ok and gun.crew==native and gun.reach_max()==r.direct_limit:
                print("PZH FACTION PASS")
                get_tree().quit()
                return
            break
    get_tree().quit(1)

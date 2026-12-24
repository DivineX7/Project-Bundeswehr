# DefiladeSE probe for a separate, headless install with isolated APPDATA.
extends Node
var g
var service
var bw
var hits=[]
var sizes=[]

func apply_blast(_at,_team,_src,lethal,radius,damage,_armour=0,_skip=null,_fling=1.0,_steel=true,_sure=0):
    hits.append([lethal,radius,damage])

func on_explosion(_at,_team,_normal=Vector3.UP,size=1,_kind=0,_db=0,_shock=false,_air=false,_seed=-1,_drone=false,_tint=Color.WHITE,_struck=false):
    sizes.append(size)

func check_blast(v,fleet):
    for custom in [false,true]:
        var shell=HeavyArtilleryShell.new()
        add_child(shell)
        if custom:
            v.launcher.configure_shell(shell)
            if shell.get_meta(&"bw_calibre_mm",0)!=155:return false
        else:
            shell.calibre=HowitzerLauncher.M119_CALIBRE
            shell.howitzer=true
        shell.team=v.team
        shell.shooter=v
        shell._game=g
        shell.live=true
        shell.net_cosmetic=true
        fleet._fit_pzh_shell(shell)
        if shell.get_script()!=HeavyArtilleryShell:return false
        shell.net_cosmetic=false
        fleet._fit_pzh_shell(shell)
        if shell.get_script()!=(fleet.PzhShell if custom else HeavyArtilleryShell):return false
        shell._game=self
        shell._burst(Vector3.ZERO,Vector3.UP)
        shell.queue_free()
    print("PZH BLAST stock vs 155 mm ",hits," FX ",sizes)
    if hits.size()!=2 or sizes.size()!=2:return false
    for i in 3:
        if not is_equal_approx(hits[1][i],hits[0][i]*(1.5 if i==2 else 1.25)):return false
    return sizes[0]>0.0 and is_equal_approx(sizes[1],sizes[0]*1.5)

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
    cfg.factions[1]=Faction.Kind.BLUE
    cfg.rts_supply=5000
    cfg.rts_enemy_general=false
    bw.pending=0
    g._start_match(cfg)
    for i in 200:
        await get_tree().create_timer(0.25,true,false,true).timeout
        if bw.active and bw.active.fleet and is_instance_valid(g.supply):
            for team in [0,1]:
                var price=g.supply.unit_price(team,CommandLayer.Tool.ARTILLERY)
                var factor=g.supply.price_factor(team)
                var base=1200 if team==0 else 650
                print("ARTILLERY PRICE team=",team," bw=",bw.active.owns(team)," points=",price," factor=",factor)
                if bw.active.owns(team)!=(team==0) or price!=roundf(base*factor):
                    print("PZH FAIL artillery price")
                    get_tree().quit(1)
                    return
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
            print("PZH FIT ",r.keys()," ",gun.reach_max()," ",gun.rounds,"/",gun.full_rounds()," reload ",gun.round_gap())
            var profile=gun.reach_max()==350.0 and gun.full_rounds()==60 and gun.rounds==60 and gun.round_gap()==6.0
            var edge=v.global_position+Vector3.RIGHT*350.0
            var range_ok=gun._flat_range(edge)<=gun.heavy_max_range() and gun._flat_range(edge+Vector3.RIGHT)>gun.heavy_max_range()
            if not r.has("internal") or r.internal!=gun.crew or not profile or not range_ok or not check_blast(v,fleet):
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
            if ok and gun.crew==native and gun.reach_max()==r.direct_limit and gun.rounds==gun.full_rounds() and gun.rounds<60:
                gun.rounds=7
                bw.active._fit(v)
                if gun.rounds!=7:break
                fleet._remove(id)
                print("PZH FACTION PASS")
                get_tree().quit()
                return
            break
    get_tree().quit(1)

# Isolated headless DefiladeSE copies with --bw-check --bw-host / --bw-client.
extends Node
const PORT=25653
var bw
var game
var net
var host
var finished=false
var started=false
var extended=false
var built=false
var selected=false
var hud_frames=0
var hud_errors=0
var icon_ok=false
var pit_ok=false
var pit_moving=false
var pit_errors=0
var blasts=[]
var sizes=[]
var effects

# Watch what actually reaches the native FX renderer on each peer.
class Effects extends ExplosionFX:
    var artillery_sizes=[]
    var mission_target=Vector3.INF
    func blast(at:Vector3,ground_y:float,size:float=1.0,kind:Kind=0,ground_shock:bool=false,air:bool=false,on_cloth:bool=false,seat:int=0,room=null) -> BlastSmoke:
        # The second howitzer at the pit can also engage across the map.
        if kind==Kind.HEAVY_ARTILLERY and at.distance_to(mission_target)<80.0:
            artillery_sizes.append(size)
            print("PZH MP FX ",at," size=",size)
        return super.blast(at,ground_y,size,kind,ground_shock,air,on_cloth,seat,room)

# Use the same rendering path for the reference. The game applies its own
# visual scale between on_explosion() and ExplosionFX.blast() on each peer.
func reference_burst(team):
    var stock=HeavyArtilleryShell.new()
    game.add_child(stock)
    stock.calibre=HowitzerLauncher.M119_CALIBRE
    stock.howitzer=true
    stock.team=team
    stock._game=game
    stock.live=true
    stock._burst(target,Vector3.UP)
    stock.queue_free()

# Sample the live round's script and calibre without applying a second hit in the match.
func check_round(shell):
    var sample=shell.get_script().new()
    add_child(sample)
    sample.calibre=shell.calibre
    sample.howitzer=shell.howitzer
    sample._game=self
    sample.live=true
    sample._burst(Vector3.ZERO,Vector3.UP)
    sample.queue_free()
    print("PZH MP blast ",blasts," FX ",sizes)
    if blasts.size()!=1 or sizes.size()!=1:return false
    var expected=[9.045*1.25,26.46*1.25,673.1088*1.5]
    for i in 3:
        if not is_equal_approx(blasts[0][i],expected[i]):return false
    return true

func apply_blast(_at,_team,_src,lethal,radius,damage,_armour=0,_skip=null,_fling=1.0,_steel=true,_sure=0):
    blasts.append([lethal,radius,damage])

func on_explosion(_at,_team,_normal=Vector3.UP,size=1,_kind=0,_db=0,_shock=false,_air=false,_seed=-1,_drone=false,_tint=Color.WHITE,_struck=false):
    sizes.append(size)

class Refresh extends Node:
    var panel
    var unit
    func _process(_dt):
        if not is_instance_valid(unit):return
        panel._hulls.assign([unit])
        panel.show()
        panel._hull_card.show()
        panel._refresh_hull()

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
    get_tree().create_timer(550,true,false,true).timeout.connect(_finish.bind(false))
    _connect.call_deferred()

func _connect():
    if host:
        net.host(PORT,false)
    else:
        await get_tree().create_timer(8,true,false,true).timeout
        net.join("127.0.0.1",PORT)

func _finish(ok):
    if finished:return
    finished=true
    ok=ok and pit_moving and pit_ok and pit_errors==0
    if is_instance_valid(effects):
        var observed=effects.artillery_sizes
        print("PZH MP rendered sizes ",observed)
        ok=ok and observed.size()==4 and observed[0]>0.0
        if ok:
            for size in observed.slice(1):
                if not is_equal_approx(size,observed[0]*1.5):ok=false
    else:
        ok=false
    print("PZH_MP ", "HOST" if host else "CLIENT", " ", "PASS" if ok else "FAIL", " hud=",hud_frames," errors=",hud_errors," mark=",icon_ok," ramp=",pit_moving," pit=",pit_ok," wrong_heading=",pit_errors)
    get_tree().quit(0 if ok else 1)

var gun_id = -1
var target: Vector3
var seen_shots = 0
var max_left = 0.0
var last_second = -1
var small_left = false
var rising = false
var recoil = false
var stable = 0
var elapsed = 0.0
var complete = false
var first_shot = 0.0
var full_load = false
var ammo_ok = false
var shell_ok = false

func _process(dt):
    if not net or finished:return
    # Map construction can stall either local peer past ENet's default
    # disconnect timeout. Keep the actual reload and aiming checks unchanged.
    if not extended:
        for prop in net.get_script().get_script_property_list():
            var transport=net.get(prop.name)
            if transport is ENetMultiplayerPeer:transport=transport.host
            if transport is ENetConnection:
                for peer in transport.get_peers():
                    if peer.get_state()==ENetPacketPeer.STATE_CONNECTED:
                        peer.set_timeout(64,120000,240000)
                        extended=true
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
    if not bw.active or not is_instance_valid(game.command) or not is_instance_valid(game.supply) or net.stage!=net.Stage.LIVE:return
    if not effects:
        effects=game._explosions
        bw.active.data.swap(effects,ExplosionFX,Effects)
        var price=game.supply.unit_price(1,CommandLayer.Tool.ARTILLERY)
        print("PZH MP PRICE ",price)
        if price!=roundf(1200.0*game.supply.price_factor(1)):
            _finish(false)
            return
    if host and net.has_live_clients() and not built:
        built=true
        var peer=net.clients.keys()[0]
        var team=game.net_game.team_of_peer(peer)
        for truck in game.vehicles:
            if truck.team!=team:continue
            var at=truck.global_position+Vector3(10,0,10)
            var v=Vehicle.new()
            game.add_child(v)
            v.setup(game,Vehicle.Kind.ARTILLERY,team,at,Vector3.FORWARD)
            v.launcher.called_only=true
            v.force=game.net_game.force_of_peer(peer)
            game.vehicles.append(v)
            bw.active._fit(v)
            check_pit(team,game.net_game.force_of_peer(peer))
            break
    var p=bw.active.fleet.parts[Vehicle.Kind.ARTILLERY]
    # Measure both the real ramp and the parked model on each machine.
    for r in p.rigs.values():
        var pos=r.v.global_position
        if absf(pos.x-40.0)>1.0 or pos.z<2.0:continue
        var forward=-r.body.global_basis.z.z
        if forward<0.99:pit_errors+=1
        if pos.z<12.0:pit_moving=true
        if pos.z>15.5 and forward>0.99:pit_ok=true
    if complete:return
    for r in p.rigs.values():
        var v=r.v
        if v.global_position.x>0:continue
        var g=v.launcher
        var cmd=game.command
        var d=cmd._dossier
        if gun_id==-1:
            gun_id=game.net_game.id_of(v)
            cmd.select_units([],[v],false)
            var refresh=Refresh.new()
            refresh.process_priority=1000
            refresh.panel=d
            refresh.unit=v
            add_child(refresh)
            get_tree().paused=false
            # Keep the impact and its dispersion away from the second vehicle on the ramp.
            target=v.global_position+Vector3(-signf(v.global_position.x)*56,0,-signf(v.global_position.z)*192)
            effects.mission_target=target
            print("INFO ",gun_id," puppet=",v.net_puppet," at=",v.global_position," target=",target)
        elapsed+=dt
        if host and not selected and elapsed>=3:
            selected=true
            reference_burst(v.team)
            if not g.fire_mission(target,0.0,3,false):
                _finish(false)
                return
        if not host and not r.has("remote"):return
        var bore=(r.tip.global_position-r.rear.global_position).normalized()
        var angle=rad_to_deg(bore.slide(Vector3.UP).angle_to((target-r.rear.global_position).slide(Vector3.UP)))
        var shots=g.fired if host else r.remote.fired
        var left=p.reload_left(r)
        if shots==0 and g.rounds==60 and g.full_rounds()==60 and g.reach_max()==975.0 and g.round_gap()==6.0:
            full_load=true
        if r.pitch_pivot.rotation.x>0.05 and r.pitch_pivot.rotation.x<0.6:rising=true
        if r.barrel.position.z>0.1:recoil=true
        if shots>seen_shots:
            print("SHOT ",shots," elapsed=",elapsed," bore=",bore," deg error=",angle," pitch=",r.pitch_pivot.rotation.x," left=",left)
            if angle>1.0 or r.pitch_pivot.rotation.x<0.6:
                _finish(false)
                return
            seen_shots=shots
            if shots==1:first_shot=elapsed
        if shots==1:
            if host and blasts.is_empty():
                for shell in game.get_children():
                    if shell is HeavyArtilleryShell and shell.shooter==v and shell.get_script()==bw.active.fleet.PzhShell:
                        shell_ok=shell.get_meta(&"bw_calibre_mm",0)==155 and check_round(shell)
                        break
            if host and g.rounds==59:ammo_ok=true
            max_left=maxf(max_left,left)
            if ceili(left)!=last_second:
                last_second=ceili(left)
                print("TIME ",left," ",d._hull_card.vm.get("arms"))
            if not host:
                icon_ok=UnitFigures.texture(Faction.Kind.BLUE,&"artillery",v.kind)==p.mark and p.mark!=null
                var arms=d._hull_card.vm.get("arms",[])
                hud_frames+=1
                if arms.size()!=2 or absf(arms[0].left-left)>0.2 or arms[0].full!=g.round_gap():
                    hud_errors+=1
                elif arms[1].word=="155 mm" and arms[1].max==60 and arms[1].n==59 and g.rounds==59:
                    ammo_ok=true
                elif elapsed-first_shot>0.5:
                    hud_errors+=1
            if left>0.6 and left<2.0:small_left=true
            if angle<1.0:stable+=1
        if shots>=2:
            complete=true
            print("CYCLE ",max_left," ",small_left," ",rising," ",recoil," ",stable)
            var ok=max_left>5.0 and small_left and rising and recoil and stable>10
            print("PZH AMMO full=",full_load," spent=",ammo_ok," shell=",shell_ok," interval=",elapsed-first_shot)
            ok=ok and full_load and ammo_ok and max_left<=6.01
            if host:ok=ok and shell_ok and absf(elapsed-first_shot-6.0)<0.3
            if not host:ok=ok and hud_frames>10 and hud_errors==0 and icon_ok
            get_tree().create_timer(20 if host else 16,true,false,true).timeout.connect(_finish.bind(ok))
        break

func check_pit(team,force_id):
    var at=Vector3(40,0,20)
    if not TankPit.placement_error(game,at,team,0.0).is_empty():return
    var pit=TankPit.new()
    game.add_child(pit,true)
    pit.setup(game,team,at,0.0,TankPit.mbt_for(team,game))
    game.pits.append(pit)
    game._pit_reach_dirty=true
    pit.finish_now()
    var v=Vehicle.new()
    game.add_child(v)
    var stage=pit.stage_point(Vehicle.Kind.ARTILLERY)
    v.setup(game,Vehicle.Kind.ARTILLERY,team,stage,-pit.axis())
    v.force=force_id
    game.vehicles.append(v)
    bw.active._fit(v)
    var r=bw.active.fleet.parts[Vehicle.Kind.ARTILLERY].rigs[v.get_instance_id()]
    v.launcher.called_only=true
    v.enter_pit(pit)
    print("PIT START ",stage," step=",v._pit_step)
    # Begin at the ramp, bypassing only pathfinding to the staging point.
    v._pit_step=Vehicle.PitStep.ALIGN
    for i in 40:
        await get_tree().create_timer(0.5).timeout
        if not is_instance_valid(v) or not is_instance_valid(r.body):return
        var forward=-r.body.global_basis.z.dot(pit.axis())
        print("PIT ",i," ",v.pit_state," ",v._pit_step," ",v.global_position," ",forward," ",v.hull_down())
        if v.hull_down():
            if forward<0.99:pit_errors+=1
            return

extends Node

# Use as the entry point of a separate headless DefiladeSE test mod after
# bw_fraktion, with -- --bw-check. Uses real launchers, trucks and MP codecs.
var failures := 0
var hits := []
var sizes := []

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    get_tree().create_timer(45,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred(api)

func check(api):
    run(api)
    get_tree().quit(0 if failures==0 else 1)

func expect(ok,what):
    if not ok:
        failures+=1
        print("MARS FAIL ",what)

func apply_blast(_at,_team,_src,lethal,radius,damage,_armour=0,_skip=null,_fling=1.0,_steel=true,_sure=0):
    hits.append([lethal,radius,damage])

func on_explosion(_at,_team,_normal=Vector3.UP,size=1,_kind=0,_db=0,_shock=false,_air=false,_seed=-1,_drone=false,_tint=Color.WHITE,_struck=false):
    sizes.append(size)

func vehicle(game,side,kind,puppet=false):
    var v=Vehicle.new()
    v.team=side
    v.kind=kind
    v.game=game
    v.net_puppet=puppet
    add_child(v)
    v._build_visual()
    return v

func snapshot(v,client):
    var codec=v.game.net_game.vehicles_part
    var buffer=StreamPeerBuffer.new()
    codec._pack_vehicle(v,buffer)
    buffer.seek(0)
    var state=codec._unpack_vehicle(buffer)
    codec._apply_vehicle(client,state,state,1.0,true)
    var n=v.launcher.rounds
    expect(buffer.get_available_bytes()==0 and state.lr==n and state.card.rounds==n and client.launcher.rounds==n,"snapshot %d" % n)

class TestPanel extends Node:
    var _hulls=[]
    var _hull_card
class Cmd extends Node:
    var _dossier
class Card extends Node:
    var vm={"name":"GRAD","hp":77}
    func show_hull(data):vm=data
class TestSidebar extends Node:
    var _cards={}
class TestTile extends Control:
    var tool=CommandLayer.Tool.GRAD
    var texture
    var label="GRAD"
    var why="Factory required"

func run(api):
    var b=api.get_se().get_node("Mod_bw_fraktion").api
    var game=api.get_game()
    var f=b.load_script("fleet.gd").new()
    var u=b.load_script("units.gd").new()
    u.api=b
    u.game=game
    u.sides=[0]
    u.data=b.load_script("marder.gd").new()
    f.session=u
    f.mounts=b.load_script("mounts.gd").new()
    var service=u.service("mars")
    var p=service.load_script("main.gd").new()
    p.api=service
    var k=Vehicle.Kind.GRAD
    f.parts[k]=p
    expect(f._prepare(p,k,service),"model and launcher")
    var v=vehicle(game,0,k)
    var red=vehicle(game,1,k)
    var client=vehicle(game,0,k,true)
    for unit in [v,red,client]:f.fit(unit)
    var g=v.launcher
    var other=red.launcher
    expect(g.full_rounds()==12 and g.rounds==12 and g.round_gap()==2.0,"capacity and cadence")
    expect(other.get_script()==GradLauncher and other.full_rounds()==30 and other.round_gap()==0.5,"stock GRAD")
    var limit=400.0
    print("MARS range ",g.reach_min(),"..",g.reach_max()," GRAD ",other.reach_min(),"..",other.reach_max())
    expect(g.reach_min()==other.reach_min() and g.reach_max()==limit,"extended range")
    expect(client.launcher.reach_max()==limit and g._rack_max_range()==limit,"client and rack range")
    var edge=v.global_position+Vector3.RIGHT*limit
    expect(not other.refusal(edge).is_empty() and not g.refusal(edge+Vector3.RIGHT).is_empty(),"range boundaries")
    expect(g.fire_mission(edge,10,1) and g.target.is_equal_approx(edge),"mission at maximum range")
    g.clear_mission()
    print("MARS aim/spread ",g._rack_aim_error(),"/",g._rack_spread_error()," GRAD ",other._rack_aim_error(),"/",other._rack_spread_error())
    expect(is_equal_approx(g._rack_aim_error(),other._rack_aim_error()*0.75),"unchanged aim error")
    expect(is_equal_approx(g._rack_spread_error(),other._rack_spread_error()*0.5),"half GRAD spread")
    var catalog=b.load_script("catalog.gd").new()
    expect(CommandLayer.Tool.GRAD in catalog.ai and CommandLayer.Tool.GRAD in catalog.shop,"AI and RTS lists")
    catalog.sides=[0]
    var proc=catalog.Procurement.new()
    proc.bw=catalog
    var shop=catalog.Shop.new()
    shop.bw=catalog
    shop.team=0
    var tool=CommandLayer.Tool.GRAD
    var supply=catalog.Prices.new()
    supply.bw=catalog
    expect(supply.unit_price(0,tool)==1000 and tool in catalog.FIXED,"fixed MARS price")
    supply.free()
    expect(shop.tool_hull(tool)==k and shop.tool_available(tool),"RTS shop")
    expect(proc._unit_tool(Facility.Kind.FACTORY,k)==tool and proc._listed(0,Facility.Kind.FACTORY,k),"AI factory slot")
    proc.free()
    shop.free()
    var cards=b.load_script("fleet_cards.gd").new()
    cards.setup(b)
    var sidebar=TestSidebar.new()
    var tile=TestTile.new()
    sidebar._cards[tool]=tile
    cards.shop(sidebar)
    expect(tile.label=="MARS" and "227 mm" in tile.tooltip_text and "45 s" in tile.tooltip_text and tile.why in tile.tooltip_text and tile.texture!=null,"RTS card")
    cards.shop(null)
    expect(tile.label=="GRAD" and tile.tooltip_text=="" and tile.texture==null,"RTS reset")
    tile.free()
    sidebar.free()
    var cmd=Cmd.new()
    var d=TestPanel.new()
    var c=Card.new()
    cmd._dossier=d
    d._hull_card=c
    d._hulls=[v]
    cards.selection(cmd,f.models)
    expect(c.vm.name=="MARS" and c.vm.hp==77 and c.vm.arms[0].n==12 and "227 mm" in c.vm.notes,"selected card")
    snapshot(v,client)
    var dest=Vector3(0,0,110)
    expect(g.fire_mission(dest,10,30) and g.owed==12,"mission limit")
    g._solve_lay()
    g._yaw=g._want_yaw
    g._elev=g._want_elev
    g._apply_lay()
    g._shot_t=0
    g.state=GradLauncher.State.FIRING
    var shots=[]
    for i in 245:
        var old=g.rounds
        g._tick_firing(0.25)
        if old!=g.rounds:
            shots.append(i*0.25)
            snapshot(v,client)
            cards.selection(cmd,f.models)
            expect(c.vm.rounds==g.rounds and c.vm.arms[0].n==g.rounds,"live card")
        if g.state!=GradLauncher.State.FIRING:break
    print("MARS shots ",shots)
    expect(shots==[0.0,2.0,4.0,6.0,8.0,10.0,35.0,37.0,39.0,41.0,43.0,45.0],"45s salvo")
    expect(g.state==GradLauncher.State.REARM_DRIVE or g.state==GradLauncher.State.REARM_LOAD,"automatic resupply")
    for shell in game.get_children():
        if shell is GradRocket and shell.shooter==v:
            f._fit_rocket(shell)
            expect(shell.get_script()==f.MarsRocket,"projectile ownership")
            if hits.is_empty():
                shell._game=self
                shell._burst(Vector3.ZERO,Vector3.UP)
            shell.queue_free()
    print("MARS blast ",hits," FX ",sizes)
    expect(hits.size()==1 and sizes==[1.5],"one scaled explosion")
    if hits.size()==1:
        expect(is_equal_approx(hits[0][0],5.0625) and is_equal_approx(hits[0][1],12.6875) and hits[0][2]==364.0,"blast radius and damage")
    var tr=vehicle(game,0,Vehicle.Kind.AMMO)
    var truck=tr.ammo
    truck.state=AmmoTruck.State.DEPLOYED
    truck.stock=20
    # Simulate arrival at the deployed truck, without map pathfinding.
    g._depot=v.global_position
    g._replan_t=6.0
    g._tick_rearm_drive(0.1)
    expect(g.state==GradLauncher.State.REARM_LOAD and g._rearm_t==30.0,"native supply arrival")
    g._truck=truck
    g._topping=true
    var loads=[]
    for i in 60:
        var old=g.rounds
        g._physics_process(0.5)
        if old!=g.rounds:
            loads.append([i+1,g.rounds])
            snapshot(v,client)
        if g.state!=GradLauncher.State.REARM_LOAD:break
    print("MARS loads ",loads," stock ",truck.stock)
    expect(loads==[[30,6],[60,12]] and truck.stock==14.0 and g.rearms==1,"two pods, one supply charge")
    expect(g.fire_mission(dest,10,6) and g.owed==6,"short mission")
    g.clear_mission()
    var before=client.launcher.rounds
    client.launcher._tick_rearm_load(35.0)
    expect(client.launcher.rounds==before,"no client-side rearming")
    g.rounds=0
    g.state=GradLauncher.State.IDLE
    g._tick_idle(1.0)
    expect(g.on_errand(),"idle auto-rearm")
    g.rounds=0
    g.sandbox_fill()
    expect(g.rounds==12,"sandbox refill")
    cards.clear()
    expect(c.vm.name=="GRAD" and not c.vm.has("_bw_fleet"),"selection reset")
    for obj in [cmd,d,c]:obj.free()
    for unit in [v,client]:f._remove(unit.get_instance_id())
    expect(g.get_script()==GradLauncher,"restore launcher")
    for unit in [v,client,red,tr]:unit.free()
    p.template.free()
    p.free()
    u.free()
    print("MARS checks complete, failures ",failures)

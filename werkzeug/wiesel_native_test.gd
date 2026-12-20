# DefiladeSE test entry for a separate, headless test installation only.
extends Node
var vehicles := []
var soldiers := []
var terrain = null
var match_over := false
var rng = RandomNumberGenerator.new()
var supply = self
var rally = Vector3.INF
var cash := 100
var men := 2

func spawn_point(): return Vector3.ZERO

func spend(_team,cost,_owner):
    cash -= cost
    return true

func spend_men(_team,count,_owner):
    men -= count
    return true

func spawn_rts_vehicle(team,at,kind,_site):
    var v = Vehicle.new()
    v.process_mode = Node.PROCESS_MODE_DISABLED
    add_child(v)
    v.setup(self,kind,team,at,Vector3.FORWARD)
    vehicles.append(v)
    return v

func _mod_init(api):
    if "--bw-wiesel-test" in OS.get_cmdline_user_args() and DisplayServer.get_name() == "headless":
        get_tree().create_timer(6.0).timeout.connect(get_tree().quit)
        check.call_deferred(api)

func check(api):
    var root = api.get_se().get_node("Mod_bundeswehr")
    var units = root.get_node("Mod_bundeswehr_units")
    print("BW_REGISTRY ",JSON.stringify(units.registry.definitions.keys()))
    var marder = root.get_node("Mod_bundeswehr_marder_test")
    var original = spawn_rts_vehicle(0,Vector3(10,0,0),Vehicle.Kind.BRADLEY,self)
    var ok = units.registry.purchase("bw_wiesel_mk20",self,self,0,0,40,2)
    if not ok or cash != 60 or men != 0 or vehicles.size() != 2:
        return
    var v = vehicles[1]
    if not marder._bradley(original) or marder._bradley(v) or original.hp != 300.0 or not original.bay:
        return
    if v.label() != "Wiesel 1 MK20" or v.hp != 65.0 or v.crew.seats() != 2 or v.bay or v.hull_ammo.tows_max or v._tow_ready():
        return
    if not v._shape.shape.size.is_equal_approx(Vector3(1.86,1.55,3.16)) or v._shape.shape == original._shape.shape:
        return
    var rig = v.get_node("Model/WieselMK20")
    var start = rig.tip.global_position
    v._mg.rotation.y = PI/2
    v._mg_pitch = 0.2
    rig._process(0.1)
    if rig.wheels.size() != 12 or rig.tip.global_position.is_equal_approx(start) or not v._mg_muzzle.global_position.is_equal_approx(rig.tip.global_position):
        return
    v.take_blast(90.0,Vector3(0,1,-1),false,Vector3.BACK)
    if not v.dead or original.dead:
        return
    var tow = spawn_rts_vehicle(0,Vector3(20,0,0),Vehicle.Kind.BRADLEY,self)
    if not units.registry.configure("bw_wiesel_tow",tow) or marder._bradley(tow):
        return
    if tow.label() != "Wiesel 1 TOW" or tow.hp != 65.0 or tow.bay or tow.hull_ammo.tows != 4 or tow.hull_ammo.stow_max != 0:
        return
    var mount = tow.get_node("Model/WieselTOW")
    var origin = tow._tow_point()
    tow._mg.rotation.y = PI/2
    mount._process(0.1)
    if mount.wheels.size()!=12 or origin.is_equal_approx(tow._tow_point()) or not mount.tip.global_position.is_equal_approx(tow._tow_point()):
        return
    var rounds = tow._mg_rounds
    tow._ifv_fire(Vector3(0,0,-45))
    if tow._mg_rounds != rounds: return
    tow.take_blast(90.0,Vector3(0,1,-1),false,Vector3.BACK)
    if not tow.dead or original.dead: return
    print("WIESEL_NATIVE_OK")
    for hull in vehicles:
        hull.queue_free()
    vehicles.clear()
    await get_tree().process_frame
    root._mod_unload()
    await get_tree().process_frame
    get_tree().quit()

extends SceneTree

# Exercise the installed firing code without starting Defilade.
const STUB = """
extends Node3D
class Target extends Node3D:
    var dead := false
    var downed := false
    var team := 1
    func chest_position() -> Vector3:
        return global_position
var _mg_target: Target
var _ifv_hull: Node
var _mg := Node3D.new()
var _mg_muzzle := Marker3D.new()
var _mg_cls := RefCounted.new()
var _mg_rounds := 0
var _mg_yaw := 0.0
var _mg_left := 0
var _mg_belt := 30
var _mg_reload := 0.0
var _mg_cd := 0.0
var team := 0
var dead := false
var trigger := false
var sight := true
var shots := []
var can_fire := true
const COAX_MIN_RANGE := 6.0
const COAX_RANGE := 70.0
const COAX_LAY := 0.069813
const COAX_BELT := 200
const COAX_RELOAD := 8.0
const COAX_INTERVAL := 0.095
const MG_SMOKE_EVERY := 3
func _can_see(_from,_target): return sight
func _sees_point(_from,_aim): return sight
func weapon_range(): return 103.68
func _shoot_mg_at(origin,aim,_smoke,_range):
    if not can_fire: return false
    shots.append([origin,aim,_mg_muzzle,_mg_cls])
    return true
func _ifv_fire(_at: Vector3) -> void:
    _mg_rounds += 1
    _mg_belt -= 1
    _mg_left = 4
    _mg_cd = 0.26
func _ifv_tick(_dt: float) -> void:
    if trigger:
        trigger = false
        _ifv_fire(_mg_target.chest_position())
"""

func _initialize():
    call_deferred("_test")

func _test():
    quit(1)
    var source = FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0].path_join("balance.gd"))
    var sc = GDScript.new()
    # Compile unchanged vehicle methods against a minimal local base class.
    var base = "extends Node\nclass Vehicle extends Node3D:\n" + STUB.substr(STUB.find("class Target")).indent("    ")
    var vars = source.substr(source.find("class Marder extends Vehicle")).split("    func weapon_range")[0]
    var fire = source.substr(source.find("    func _ifv_fire(")).split("    func _fire_tow")[0]
    sc.source_code = base+"\n"+vars+fire+source.substr(source.find("    func _ifv_tick("))
    assert(sc.reload()==OK)
    var v = sc.get_script_constant_map().Marder.new()
    root.add_child(v)
    v.add_child(v._mg)
    v._mg.add_child(v._mg_muzzle)
    v.bw_mg = Marker3D.new()
    v._mg.add_child(v.bw_mg)
    v.bw_mg.position = Vector3(-0.80,-0.032,-0.24)
    v.bw_kit = RefCounted.new()
    v.bw_belt = 200
    var sounds := []
    v.bw_sound = func(weapon): sounds.append(weapon)
    var tip = v._mg_muzzle
    var kit = v._mg_cls
    var target = sc.get_script_constant_map().Vehicle.get_script_constant_map().Target.new()
    root.add_child(target)
    target.position = Vector3(0,0,-10)
    v._mg_target = target
    v._ifv_tick(0.1)
    assert(v.shots.is_empty())
    v._ifv_fire(Vector3(0,0,-200))
    v.can_fire = false
    assert(not v.bw_fire(target.global_position))
    assert(sounds.is_empty() and v.bw_belt==200 and v._mg_belt==30)
    v.can_fire = true
    v.trigger = true
    v._ifv_tick(0.1)
    assert(sounds==["20mm","MG3"])
    assert(v._mg_left>0 and v._mg_belt==29 and v.bw_belt==199)
    assert(v.shots[0]==[v.bw_mg.global_position,target.global_position,v.bw_mg,v.bw_kit])
    assert(v._mg_muzzle==tip and v._mg_cls==kit and is_equal_approx(v._mg_cd,0.208))
    v._ifv_tick(0.01)
    assert(v.shots.size()==1)
    v._ifv_tick(0.10)
    assert(v.shots.size()==2 and v._mg_belt==29)
    v._mg_yaw = 1.0
    v._ifv_tick(0.2)
    v._mg_yaw = 0
    v.sight = false
    v._ifv_tick(0.2)
    v.sight = true
    v._ifv_hull = target
    v._ifv_tick(0.2)
    v._ifv_hull = null
    v._ifv_tick(0.2)
    assert(v.shots.size()==2)
    v._mg_reload = 1.0
    v._ifv_tick(0.2)
    assert(v.shots.size()==3)
    target.position.z = -80
    v._ifv_tick(0.2)
    target.position.z = -20
    target.team = 0
    v._ifv_tick(0.2)
    assert(v.shots.size()==3)
    assert(sounds==["20mm","MG3","MG3","MG3"] and v.bw_belt==197)
    target.free()
    v.free()
    print("MARDER_COAX_TEST_OK")
    quit(0)

extends RefCounted

const TYPES = """
class MenuMusic:
    static func sfx_bus(): return &"SFX"
class Soldier extends Node3D:
    pass
class CannonShell extends Node:
    var armour := 100.0
    var harm_k := 1.0
    func _burst(at: Vector3, normal: Vector3, body: Object = null) -> void: pass
class Rocket extends CannonShell:
    var tow := true
class Vehicle extends Node3D:
    enum Kind {BRADLEY=9}
    const RICOCHET_BLEED = 0.1
    var force := 0
    var net_puppet := false
    var _tow_t := 0.0
    var tows_fired := 0
    var hull_ammo
    func take_test_crate():
        if hull_ammo.crates<=0:
            return false
        hull_ammo.crates -= 1
        return true
    var kind := 0
    static func mg_class(_x): return RefCounted.new()
    static func ifv_gun_reach() -> float: return 100.0
    static func tow_reach() -> float: return 200.0
    func _tow_ready(): return true
    func _ifv_hull_ok(v,sight,reach,minimum): return true
    func _ifv_pick_hull(sight,reach,minimum): return null
    func _mg_man_in_envelope(who): return true
    func _fire_tow(_at):
        tows_fired += 1
        _tow_t = 45.0
    func is_ifv(): return true
    func is_tank(): return false
"""

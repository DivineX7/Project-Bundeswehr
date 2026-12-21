extends RefCounted
class Rig extends RefCounted:
    var root: Node3D
    var _muzzle: Marker3D
    var _breech: Marker3D
    func valid(): return true
    func hitch_now(): pass
class Gun extends Node3D:
    const M119_CALIBRE := 0.72
    enum State {IDLE,LAYING,FIRING}
    var state := State.FIRING
    var owed := 2
    var masked_now := false
    enum Stance {PACKED,DEPLOYED}
    var _stance := Stance.PACKED
    var target := Vector3.INF
    var rig := Rig.new()
    var rounds := 14
    var crew
    var fired := 0
    var _reload_left := 0.0
    var _want_heavy_elev := 0.6
    func full_rounds() -> int: return 14
    func round_gap() -> float: return 10.0
    func _steer_round(_shell:Node3D) -> void: pass
    func _fire_heavy() -> bool:
        _reload_left=11.0
        return true
    func reach_min() -> float: return 60.0
    func reach_max() -> float: return 420.0
    func heavy_max_range() -> float: return 420.0
    func _flat_range(to:Vector3) -> float: return Vector2(to.x,to.z).length()
    func accepts(d:float) -> bool:
        var measured=_flat_range(Vector3(d,0,0))
        return measured>=reach_min() and measured<=heavy_max_range()
    func busy(): return state!=State.IDLE
    func on_errand(): return false
    func attempt_shot(dt):
        crew.want_fire=false
        crew.tick(dt)
        if not crew.take_pull():
            return false
        fired+=1
        owed-=1
        rounds-=1
        return true

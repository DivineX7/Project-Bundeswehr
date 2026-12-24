extends RefCounted

const TURN := 1.15
var data

# The shared hull swap preserves the damage fraction on the host. Replicas
# already receive absolute HP, so only their maximum changes.
func attach(r):
    var v = r.v
    var f = r.f
    if v.kind != Vehicle.Kind.APACHE or v.get_script() != Vehicle or f.get_script() != Helicopter:
        return false
    data._swap_hull(v,TigerHull)
    data.swap(f,Helicopter,TigerFlight)
    r.hover = f.hover_yaw_rate
    r.yaw = f.yaw_rate
    f.hover_yaw_rate = r.hover * TURN
    f.yaw_rate = r.yaw * TURN
    return true

func detach(r):
    if is_instance_valid(r.f) and r.f.get_script() == TigerFlight:
        r.f.hover_yaw_rate = r.hover
        r.f.yaw_rate = r.yaw
        data.swap(r.f,Helicopter,Helicopter)
    if is_instance_valid(r.v) and r.v.get_script() == TigerHull:
        data._swap_hull(r.v,Vehicle)

class TigerHull extends Vehicle:
    func max_hp() -> float:
        return super.max_hp() * 0.90

class TigerFlight extends Helicopter:
    # Keep native target selection, Hellfires, rocket salvos and rearming.
    # Suppress the cannon before it can create a shot, sound or network event.
    func _tick_cannon(_delta: float) -> void:
        pass

    func tick(delta: float) -> void:
        var before := Vector2(_vel.x,_vel.z).length()
        super.tick(delta)
        if not is_instance_valid(veh) or veh.net_puppet or veh.dead:
            return
        var horizontal := Vector2(_vel.x,_vel.z)
        var speed := horizontal.length()
        if speed > before and speed < top_speed:
            var boosted := minf(top_speed,before + (speed - before) * 1.10)
            horizontal = horizontal.normalized() * boosted
            _vel = Vector3(horizontal.x,_vel.y,horizontal.y)

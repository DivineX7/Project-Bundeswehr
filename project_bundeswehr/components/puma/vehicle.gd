extends RefCounted

# The game owns movement, visibility, commands, team, guidance and damage.
# Only change the individual Bradley instance assigned by the vehicle registry.
const BELT=200
const RESERVE=1800
const MG_INTERVAL=.075
const MG_RANGE=70.
const LAY=.06981317

class Bay extends TroopBay:
    func inside_capacity() -> int:
        return 6

    func top_capacity() -> int:
        return 0

    func _top_slots() -> Array:
        return []

    # No automatic smoke screen when passengers dismount.
    func _pop_smoke(_at:Vector3,_take:int=-1) -> void:
        pass

class Puma extends Vehicle:
    var bw_rig
    var bw_kit
    var bw_belt=200
    var bw_spare=1800
    var bw_rest=0.
    var bw_burst=0
    var bw_target=0
    var bw_shots=[0,0,0]
    var bw_launch=-1
    var bw_last_tube=2
    var bw_before=[]
    var bw_store=[]

    func label() -> String:
        return "Puma S1"

    func max_hp() -> float:
        return 500.

    func top_speed() -> float:
        return 6.25

    func take_blast(amount: float, from := Vector3.INF, glancing := false, arrive := Vector3.ZERO, glance_dir := Vector3.ZERO) -> void:
        if is_instance_valid(bw_rig):bw_rig.last_hit=from
        super.take_blast(amount,from,glancing,arrive,glance_dir)

    func bw_fire(which):
        bw_shots[mini(2,which)]=(bw_shots[mini(2,which)]+1)&65535
        bw_rig.fire(which)

    func _ifv_fire(at: Vector3) -> void:
        if net_puppet or dead or not is_instance_valid(bw_rig):return
        bw_rig.align()
        var before=_mg_rounds
        super._ifv_fire(at)
        if before!=_mg_rounds:
            _mg_cd=.30
            bw_target=_mg_target.get_instance_id() if is_instance_valid(_mg_target) and not is_instance_valid(_ifv_hull) else 0
            bw_fire(0)

    func _tow_point() -> Vector3:
        if not is_instance_valid(bw_rig):return super._tow_point()
        bw_rig.align()
        var port=bw_launch
        if port<0:port=2 if hull_ammo and hull_ammo.tows>=2 else 3
        return bw_rig.ports[port].global_position

    func _fire_tow(at: Vector3) -> void:
        if net_puppet or dead or not hull_ammo or hull_ammo.tows<=0 or not is_instance_valid(bw_rig):return
        var before=tows_fired
        bw_launch=2 if hull_ammo.tows>=2 else 3
        super._fire_tow(at)
        if before!=tows_fired:
            bw_last_tube=bw_launch
            bw_fire(bw_launch)
            _tow_t=.52
        bw_launch=-1

    # Only the MG4 is allowed to use the coaxial position.
    func _coax_tick(_delta: float, _err: float) -> void:
        pass

    func _ifv_tick(delta: float) -> void:
        if net_puppet or dead:return
        bw_rest=maxf(0.,bw_rest-delta)
        if bw_belt==0 and bw_rest<=0. and bw_spare>0:
            bw_belt=mini(BELT,bw_spare)
            bw_spare-=bw_belt
        super._ifv_tick(delta)
        if dead or not is_instance_valid(bw_rig) or not is_instance_valid(_mg_target) or is_instance_valid(_ifv_hull) or _mg_target.dead or _mg_target.downed or _mg_target.team==team:
            bw_burst=0
            bw_target=0
            return
        if bw_target!=_mg_target.get_instance_id() and _mg_belt>0 and _mg_reload<=0.:return
        if bw_rest>0. or bw_belt<=0 or not is_instance_valid(_mg):return
        var aim=_mg_target.chest_position()
        var diff=aim-_mg.global_position
        if absf(angle_difference(_mg_yaw,atan2(-diff.x,-diff.z)-global_rotation.y))>LAY:return
        bw_rig.align()
        var origin=bw_rig.ports[1].global_position
        if not _can_see(origin,_mg_target):return
        bw_mg4(aim)

    func bw_mg4(aim:Vector3):
        if dead or net_puppet or bw_rest>0. or bw_belt<=0 or not aim.is_finite():return
        var origin=bw_rig.ports[1].global_position
        var reach=origin.distance_to(aim)
        if reach<6. or reach>MG_RANGE or not _sees_point(origin,aim):return
        var original=_mg_cls
        var tip=_mg_muzzle
        _mg_muzzle=bw_rig.mg_marker
        _mg_cls=bw_kit
        # The eight custom reports replace the standard coax sound.
        _shoot_mg_at(origin,aim,MG_SMOKE_EVERY,MG_RANGE,Game.Sfx.HULL_COAX,-80.)
        _mg_cls=original
        _mg_muzzle=tip
        bw_belt-=1
        bw_burst=(bw_burst+1)%10
        bw_rest=MG_INTERVAL if bw_burst else .8
        if bw_belt==0:bw_rest=6.
        bw_fire(1)

# Only the engine resolves hits. Extra particles use the same positions and
# normals and never issue a second blast, damage call or network command.
class Round extends CannonShell:
    var bw_rig
    func _burst(at: Vector3, normal: Vector3, body: Object = null) -> void:
        if is_instance_valid(bw_rig) and bw_rig.active and bw_rig.is_inside_tree():
            bw_rig.fx.impact(at,normal,.76,bw_rig.sounds)
        super._burst(at,normal,body)

class Missile extends Rocket:
    var bw_rig
    func _burst(at: Vector3, normal: Vector3, body: Object = null) -> void:
        if is_instance_valid(bw_rig) and bw_rig.active and bw_rig.is_inside_tree():
            bw_rig.fx.explosion(at,bw_rig.sounds)
        super._burst(at,normal,body)

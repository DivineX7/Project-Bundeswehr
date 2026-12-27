extends RefCounted

# Direct fire never submits a movement or an artillery order.
const MIN_DISTANCE := 25.0
const FRIEND_RADIUS := 20.0
const SCAN_PERIOD := 0.30
const SETTLE := 0.35
var contact
var infantry := false
var direction := Vector3.ZERO
var scan_in := 0.0
var steady := 0.0
var cooldown := 0.0
var idle_state
var deployed_stance
var backend
var api
var shots := 0
var direct_round := -1
var report_in := 1.0
var reports := 0

func setup(service,adapter,idle,deployed):
    api = service
    backend = adapter
    idle_state = idle
    deployed_stance = deployed

# Fleet validates Bundeswehr ownership. The host simulates all selected
# sides, including the opponent and teams controlled by remote players.
func controls(v, networked: bool) -> bool:
    if v.net_puppet:
        return false
    if not networked:
        return v.team==api.get_player_team()
    if not is_instance_valid(v.game.net_game):
        return false
    var net = v.game.net_game.get_node_or_null("NetSession")
    return is_instance_valid(net) and net.is_host() and net.stage==net.Stage.LIVE

func available(r) -> bool:
    var v = r.v
    var g = r.gun
    if v.dead or v.net_puppet or g.crew!=r.internal or g.rounds<=0:
        return false
    if g.state!=idle_state or g.owed>0 or g.busy() or g.on_errand() or g.get("_from_unit") is Node or g.get("_room_drive")==true:
        return false
    if g._stance!=r.packed and g._stance!=deployed_stance:
        return false
    if v.has_orders() or not v.route_queue.is_empty() or v.velocity.length_squared()>0.04:
        return false
    return not (v.has_meta("direct_control") or v.has_meta("manual_driver") or v.get("hold_fire")==true)

func _clear():
    contact = null
    steady = 0.0
    direction = Vector3.ZERO

func _eligible(v,unit,foot:bool) -> bool:
    if not is_instance_valid(unit) or not unit.is_inside_tree() or unit.dead or unit.team!=1-v.team:
        return false
    if foot:
        return not (unit.downed or unit.cuffed or unit.surrendered or unit.carrier or unit.stowed())
    return not unit.heli

func _point(unit,foot:bool) -> Vector3:
    return unit.chest_position() if foot else unit.sight_point()

func _clear_ray(v,unit,origin:Vector3,at:Vector3) -> bool:
    var query := PhysicsRayQueryParameters3D.create(origin,at)
    query.exclude = [v.get_rid()]
    query.hit_from_inside = true
    var hit:Dictionary = v.get_world_3d().direct_space_state.intersect_ray(query)
    return hit.is_empty() or hit.collider==unit or (hit.collider is Node and unit.is_ancestor_of(hit.collider))

func _visible(r,unit,foot:bool,reach:float) -> bool:
    var v = r.v
    if not _eligible(v,unit,foot):
        return false
    var eye:Vector3 = r.turret.global_position+Vector3.UP*1.25
    var at := _point(unit,foot)
    var d := eye.distance_to(at)
    if not at.is_finite() or d<MIN_DISTANCE or d>reach or v.game.smoke_blocks(eye,at):
        return false
    var seen:bool = v._can_see(eye,unit) if foot else v._sees_hull(eye,unit)
    return seen and _clear_ray(v,unit,eye,at)

func _safe(v,at:Vector3,origin:Vector3) -> bool:
    for group in [v.game.soldiers,v.game.vehicles]:
        for ally in group:
            if not is_instance_valid(ally) or ally==v or ally.dead or ally.team!=v.team or not ally.is_inside_tree():
                continue
            var p:Vector3 = ally.global_position
            if p.distance_squared_to(at)<FRIEND_RADIUS*FRIEND_RADIUS:
                return false
            var middle := p+Vector3.UP
            var margin := 1.5 if ally.has_method("chest_position") else 4.0
            if Geometry3D.get_closest_point_to_segment(middle,origin,at).distance_squared_to(middle)<margin*margin:
                return false
    return true

func _acquire(r,reach:float):
    var v = r.v
    var best := INF
    for foot in [false,true]:
        var pool = v.game.near(v.global_position,reach) if foot else v.game.vehicles
        for unit in pool:
            if not _eligible(v,unit,foot):
                continue
            var d:float = v.global_position.distance_squared_to(unit.global_position)
            if d>=best or not _visible(r,unit,foot,reach) or not _safe(v,_point(unit,foot),r.rear.global_position):
                continue
            contact = unit
            infantry = foot
            best = d
        if is_instance_valid(contact):
            return

func update(r,dt:float):
    cooldown = maxf(0.0,cooldown-dt)
    if reports<3:
        report_in-=dt
        if report_in<=0:
            reports+=1
            report_in=8.0
            var g=r.gun
            var v=r.v
            var seen=0
            var safe=0
            var reach:float=backend.sight(v)
            for foot in [true,false]:
                for u in (v.game.near(v.global_position,reach) if foot else v.game.vehicles):
                    if _visible(r,u,foot,reach):
                        seen+=1
                        if _safe(v,_point(u,foot),r.rear.global_position):
                            safe+=1
            api.log_info("PzH DF %s available=%s team=%s/%s state=%s/%s stance=%s ordered=%s busy=%s owed=%s ammo=%s seen=%d safe=%d tracking=%s wait=%.1f/%.1f/%.1f" % [v.name,available(r),v.team,api.get_player_team(),g.state,idle_state,g._stance,v.has_orders(),g.busy(),g.owed,g.rounds,seen,safe,is_instance_valid(contact),cooldown,g._reload_left,r.internal._remaining])
    # Packed launchers may stop ticking their native loader between orders.
    if direct_round==r.gun.fired:
        r.internal._remaining = minf(r.internal._remaining,cooldown)
        r.gun._reload_left = minf(r.gun._reload_left,cooldown)
        if cooldown<=0:
            direct_round = -1
    elif r.gun.rounds<r.rounds:
        cooldown = maxf(cooldown,r.gun.round_gap())
    if not available(r):
        _clear()
        scan_in = 0.0
        return
    scan_in -= dt
    if scan_in<=0:
        scan_in = SCAN_PERIOD
        var reach := minf(backend.sight(r.v),r.get("direct_limit",r.gun.reach_max()))
        if not _visible(r,contact,infantry,reach) or not _safe(r.v,_point(contact,infantry),r.rear.global_position):
            _clear()
            _acquire(r,reach)
    elif not is_instance_valid(contact):
        _clear()
        return
    if not _eligible(r.v,contact,infantry):
        _clear()
        return
    var delta:Vector3 = _point(contact,infantry)-r.rear.global_position
    var flat := delta.slide(Vector3.UP)
    var angle := atan2(delta.y,flat.length())+0.045
    if angle< -0.045 or angle>0.45:
        _clear()
        return
    direction = flat.normalized()*cos(angle)+Vector3.UP*sin(angle)

func try_fire(r,dt:float):
    if direction.is_zero_approx() or not is_instance_valid(contact):
        return
    var bore:Vector3 = (r.tip.global_position-r.rear.global_position).normalized()
    if bore.dot(direction)<0.99999:
        steady = 0.0
        return
    steady += dt
    if steady<SETTLE or cooldown>0 or r.gun._reload_left>0.5 or r.internal._remaining>0:
        return
    var v = r.v
    if not available(r) or not _visible(r,contact,infantry,minf(backend.sight(v),r.get("direct_limit",r.gun.reach_max()))):
        _clear()
        return
    var at := _point(contact,infantry)
    var origin:Vector3 = r.tip.global_position
    if not _safe(v,at,r.rear.global_position) or not _clear_ray(v,contact,r.rear.global_position,origin) or not _clear_ray(v,contact,origin,at) or v.game.smoke_blocks(origin,at):
        _clear()
        return
    if backend.shoot(r.gun,v,origin,at,bore):
        cooldown = r.gun.round_gap()
        direct_round = r.gun.fired
        r.internal._seen_shots = direct_round
        r.internal._remaining = cooldown
        r.internal.loaded = false
        shots += 1
        if shots<=3:
            api.log_info("PzH direct fire %s target=%s distance=%d remaining=%d" % [v.name,"infantry" if infantry else "vehicle",origin.distance_to(at),r.gun.rounds])
    steady = 0.0

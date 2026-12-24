extends RefCounted

# Defilade 0.1.261 filters F through HullAim.tanks_of() before calling open().
# Extend only the NO_GUN branch. Tanks keep their own aim tool and NetHullAim.
const V = Vehicle.Kind
const No = HullAim.No
const CHANNEL = 120
const TAG = 0x42574631
enum Action { TRACK, FIRE, RELEASE, ANSWER }
const TIMEOUT = 2.0
const TOW = "bw_wiesel_tow"
var session
var tool
var link
var hands = {}
var limits = {}

func start(owner):
    session = owner
    link = owner.wiesel.link
    if link:
        var net = link.net
        if CHANNEL in net.Msg.values() or net.handlers.has(CHANNEL):
            owner.api.log_error("Direct fire channel already in use.")
            session = null
            return
        net.handlers[CHANNEL] = _receive
    bind_command(owner.game.command)

func bind_command(cmd):
    if not session:return
    if is_instance_valid(tool) and tool.cl==cmd:return
    _unbind()
    if not is_instance_valid(cmd):return
    var native = HullAimTool.of(cmd)
    if is_instance_valid(native) and native.get_script()==HullAimTool:
        session.data.swap(native,HullAimTool,FireTool)
        native.fire_control = self
        tool = native

func _unbind():
    if is_instance_valid(tool) and tool.get_script()==FireTool and tool.fire_control==self:
        if tool.manual:tool.close()
        session.data.swap(tool,HullAimTool,HullAimTool)
    tool = null

func stop():
    if not session:return
    _unbind()
    if link and is_instance_valid(link.net) and link.net.handlers.get(CHANNEL)==_receive:
        link.net.handlers.erase(CHANNEL)
    for peer in hands.keys():_release(peer)
    session = null
    link = null

func _own(v,cmd):
    return is_instance_valid(v) and v is Vehicle and v.is_inside_tree() and not v.dead \
        and session.owns(v.team) and v.team==cmd.team and v.force==cmd.force \
        and not cmd.spectating and not session.game.match_over and session.game.cfg==session.cfg

func _gun(v):
    if v.kind==V.SAM:return v.aad is FlakGuns and is_instance_valid(v.aad._turret)
    return v.kind in [V.BRADLEY,V.MAXXPRO,V.STRYKER] and is_instance_valid(v._mg) \
        and is_instance_valid(v._mg_muzzle) and v.hull_ammo!=null and v._mg_cls!=null

class FireTool extends HullAimTool:
    var fire_control
    var manual = false
    var next_send = 0
    var previous = Vector3.INF

    func _say(why:int) -> void:
        if why==HullAim.No.NO_GUN and not manual and not is_open() and _try_vehicle():return
        super._say(why)

    func _try_vehicle():
        if not fire_control or cl.selected_vehicles.size()!=1:return false
        var v = cl.selected_vehicles[0]
        if not fire_control._own(v,cl):return false
        # The battery UI already handles the volley, range and host order.
        if v.kind in [Vehicle.Kind.ARTILLERY,Vehicle.Kind.GRAD] and v.launcher:
            return cl._begin_fire_mission()
        if not fire_control._gun(v) and not (v.heli and v.kind in [Vehicle.Kind.APACHE,Vehicle.Kind.BLACKHAWK]):return false
        manual = true
        hulls.assign([v])
        _open_ms = Time.get_ticks_msec()
        _word = ""
        last_word = ""
        _shot_at = Vector3.INF
        previous = Vector3.INF
        next_send = 0
        set_process(true)
        poll()
        return manual

    func is_open() -> bool:
        return manual or super.is_open()

    func _valid():
        return is_instance_valid(cl) and hulls.size()==1 and is_instance_valid(hulls[0]) \
            and cl.selected_vehicles==hulls and fire_control._own(hulls[0],cl)

    func close() -> void:
        if not manual:
            super.close()
            return
        manual = false
        if hulls.size()==1 and is_instance_valid(hulls[0]):
            fire_control.order(hulls[0],Action.RELEASE,Vector3.ZERO)
        hulls.clear()
        _word = ""
        _shot_at = Vector3.INF
        set_process(false)

    func poll() -> void:
        if not manual:
            super.poll()
            return
        if not _valid():
            close()
            return
        var now = Time.get_ticks_msec()
        if hulls[0].heli or now<next_send:return
        var at = _point()
        if not at.is_finite():return
        if previous.is_finite() and previous.distance_squared_to(at)<0.25 and now<next_send+400:return
        previous = at
        next_send = now+100
        fire_control.order(hulls[0],Action.TRACK,at)

    func fire_click() -> void:
        if not manual:
            super.fire_click()
            return
        if not _valid():
            close()
            return
        var v = hulls[0]
        if v.heli:
            # Door guns and helicopter weapons require a live attack target.
            var target = cl._attack_target_under_mouse()
            if not target or not v.can_attack(target) or not cl._attack_click(target):
                _say(HullAim.No.NO_LINE)
            else:close()
            return
        var at = _point()
        if not at.is_finite():return
        clicks += 1
        _shot_ms = Time.get_ticks_msec()
        _shot_at = at
        fire_control.order(v,Action.FIRE,at)

    func draw(im:ImmediateMesh) -> void:
        if not manual:
            super.draw(im)
            return
        if not _valid():return
        var at = _point()
        if at.is_finite():_ring(im,at,RING_R,Color("d4e5ac"))

func order(v,action,at):
    if not session or not is_instance_valid(v) or v.heli:return
    if link and link.net.is_client():
        var id = link.ng.id_of(v)
        if id<=0:return
        var b = link.net.packet(CHANNEL)
        b.put_u32(TAG)
        b.put_u8(action)
        b.put_u32(id)
        for n in [at.x,at.y,at.z]:b.put_float(n)
        link.net.send(b,1,false)
    elif _own(v,session.game.command) or action==Action.RELEASE:
        _apply(0,v,action,at)

func _receive(peer,b):
    if b.get_available_bytes()<9 or b.get_u32()!=TAG:return
    var action = b.get_u8()
    var id = b.get_u32()
    if id<=0:return
    if link.net.is_client():
        if peer!=1 or action!=Action.ANSWER or b.get_available_bytes()!=1:return
        var why = b.get_u8()
        if HullAim.WORD.has(why) and is_instance_valid(tool) and tool.manual and tool._valid() and link.ng.id_of(tool.hulls[0])==id:
            tool._say(why)
        return
    if action>Action.RELEASE or b.get_available_bytes()!=12 or not link.net.is_host():return
    if not link.net.clients.has(peer) or session.game.match_over or session.game.cfg!=session.cfg:return
    var point = Vector3(b.get_float(),b.get_float(),b.get_float())
    if not point.is_finite():return
    var now = Time.get_ticks_msec()/1000
    var bucket = limits.get(peer,{})
    if bucket.get("time")!=now:
        bucket = {"time":now,"n":0}
        limits[peer] = bucket
    bucket.n += 1
    if bucket.n>32:return
    for v in session.game.vehicles:
        if not is_instance_valid(v) or v.dead or link.ng.id_of(v)!=id:continue
        if link.authorized(peer,v.team,v.force):_apply(peer,v,action,point)
        return

func _answer(peer,v,why):
    if peer==0:
        if is_instance_valid(tool) and tool.manual:tool._say(why)
        return
    var b = link.net.packet(CHANNEL)
    b.put_u32(TAG)
    b.put_u8(Action.ANSWER)
    b.put_u32(link.ng.id_of(v))
    b.put_u8(why)
    link.net.send(b,peer,false)

func _release(peer):
    var state = hands.get(peer)
    if not state:return
    hands.erase(peer)
    var v = state.v
    if is_instance_valid(v) and v.hull_direct==state.direct and not v.dead:
        if state.acquired:HullDirect.set_on(v,false)
        else:state.direct.shell_at = state.previous

func _apply(peer,v,action,at):
    var state = hands.get(peer)
    if action==Action.RELEASE:
        if state and state.v==v:_release(peer)
        return
    if v.net_puppet or v.dead or not _gun(v) or not at.is_finite() or not HullDirect.can(v):return
    if state and state.v!=v:
        _release(peer)
        state = null
    if not state:
        for other in hands.values():
            if other.v==v:return
        var acquired = v.hull_direct==null
        if acquired:HullDirect.set_on(v,true)
        if not v.hull_direct:return
        state = {"v":v,"direct":v.hull_direct,"acquired":acquired,"previous":v.hull_direct.shell_at,
            "shot":Vector3.INF,"lay":0.0,"wait":0.0}
        v.hull_direct.shell_at = Vector3.INF
        hands[peer] = state
    state.at = at
    state.life = TIMEOUT
    if action==Action.FIRE:
        if state.shot.is_finite():
            _answer(peer,v,No.LOADING)
            return
        state.shot = at
        state.lay = 0.0
        state.wait = 5.0

func physics(dt):
    for peer in hands.keys():
        var state = hands[peer]
        var v = state.v
        state.life -= dt
        if not is_instance_valid(v) or not v.is_inside_tree() or v.dead or v.net_puppet or state.life<=0 \
            or not _gun(v) or v.hull_direct!=state.direct or session.game.match_over \
            or (peer!=0 and not link.authorized(peer,v.team,v.force)):
            _release(peer)
            continue
        var firing = state.shot.is_finite()
        var at = state.shot if firing else state.at
        var why = _step(state,at,dt,firing)
        if not firing:continue
        state.wait -= dt
        if why==No.NOT_LAID and state.wait>0:continue
        state.shot = Vector3.INF
        if why!=No.OK:_answer(peer,v,why)

# The host uses the vehicle's fitted profile and actual ammunition. A click
# keeps its point while the turret turns, even if the pointer moves away.
func _step(state,at,dt,firing):
    var v = state.v
    var flak = v.aad as FlakGuns
    var tow = v.get_meta(&"bw_unit_id","")==TOW
    var pivot = flak._turret if flak else v._mg
    var local = v.global_basis.inverse()*(at-pivot.global_position)
    var yaw = atan2(-local.x,-local.z)
    var pitch = atan2(local.y,Vector2(local.x,local.z).length())
    var aligned
    if flak:
        var spec = flak.spec
        # With no aircraft locked the native AA tick returns to its stowed
        # pose. Accumulate the player's traverse independently of that tick.
        state.yaw = rotate_toward(state.get("yaw",flak._yaw),yaw,spec.get("traverse",PI*0.5)*dt)
        var elevation = clampf(pitch,spec.get("elev_min",-0.17),spec.get("elev_max",1.43))
        state.pitch = move_toward(state.get("pitch",flak._pitch),elevation,spec.get("elev_rate",PI*0.25)*dt)
        flak._yaw = state.yaw
        flak._pitch = state.pitch
        flak._apply()
        aligned = absf(angle_difference(flak._yaw,yaw))<FlakGuns.LAY_TOL_GUN and absf(pitch-flak._pitch)<FlakGuns.LAY_TOL_GUN
    else:
        var rate = Vehicle.IFV_TRAVERSE if v.is_ifv() else v._mg_trav
        if v.hatch:rate *= v.hatch.traverse()
        v._mg_yaw = rotate_toward(v._mg_yaw,yaw,rate*dt)
        v._mg.rotation.y = v._mg_yaw
        aligned = absf(angle_difference(v._mg_yaw,yaw))<(Vehicle.IFV_LAY if v.is_ifv() else v._mg_lay_e)
        if v.apc_gun and is_instance_valid(v._mg_barrel):
            var spec = v.apc_gun.spec
            v._mg_pitch = move_toward(v._mg_pitch,clampf(pitch,spec.lo,spec.hi),spec.elevate*dt)
            v._mg_barrel.rotation.x = v._mg_pitch
            aligned = aligned and absf(pitch-v._mg_pitch)<v._mg_lay_e
    if not firing:return No.OK
    var distance = v.global_position.distance_to(at)
    var reach = FlakGuns.GROUND_REACH if flak else v.weapon_range()
    var minimum = flak.spec.get("min_range",9.0) if flak else (Vehicle.TOW_MIN_RANGE if tow else v._min_range())
    if distance<minimum:return No.TOO_CLOSE
    if distance>reach:return No.OUT_OF_RANGE
    if not state.direct.manned():return No.NO_GUNNER
    if not aligned:
        state.lay = 0.0
        return No.NOT_LAID
    var origin = flak.tracker().global_position if flak else (v._tow_point() if tow else v._mg_muzzle.global_position)
    var target = HullAim.hull_at(v,at)
    var point = target.sight_point() if is_instance_valid(target) else at+Vector3.UP*0.15
    if not v._sees_point(origin,point,target):return No.NO_LINE
    if HullAim._friendly(v,origin,point,target):return No.FRIENDLY
    if flak:
        return _flak_round(v,flak,point)
    elif tow:
        if v.hull_ammo.tows<=0:return No.OUT_OF_AMMO
        if not v._tow_ready():return No.LOADING
        state.lay += dt
        if state.lay<Vehicle.TOW_AIM:return No.NOT_LAID
        v._fire_tow(point)
    else:
        if v._mg_cd>0 or v._mg_reload>0:return No.LOADING
        if v._mg_belt<=0:return No.OUT_OF_AMMO
        if v.hatch and not v.hatch.may_fire():return No.NO_GUNNER
        if v.is_ifv():
            v._mg_left = 1
            v._ifv_fire(point)
        else:
            # _shoot_mg_at emits the round only. The native MG caller owns
            # belt, cooldown and flash, including on a miss.
            v._mg_belt -= 1
            v._mg_rounds += 1
            v._mg_cd = v._mg_iv
            v._mg_flash = 1.0
            if v._mg_belt==0:v._mg_reload = v._mg_rl
            if v.apc_gun:
                v.apc_gun.on_round()
                v.apc_gun.burst_done()
            v._shoot_mg_at(origin,point,Vehicle.MG_SMOKE_EVERY,reach)
    return No.OK

# AirDefence normally requires a tracked soldier to maintain a ground burst.
# Use a single live flak projectile for a point order, alternating barrels.
func _flak_round(v,flak,point):
    if flak.rounds<=0:return No.OUT_OF_AMMO
    if flak.state==AirDefence.State.REARM:return No.LOADING
    for left in flak._gun_left:
        if left>0:return No.LOADING
    if flak._muzzles.is_empty():return No.NO_GUN
    var barrel = flak.rounds_fired % flak._muzzles.size()
    if flak._gun_cd[barrel]>0:return No.LOADING
    var muzzle = flak._muzzles[barrel].global_position
    var dir = muzzle.direction_to(point)
    var spec = flak.spec
    var spread = spec.get("sd",Vector2(1.0,1.3))
    var shells = FlakShells.of(v.game)
    if not shells or not shells.fire(muzzle,dir*spec.get("v0",340.0),v.team,v,0.0,randf_range(spread.x,spread.y),spec.get("drag",0.2),false,true,false):
        return No.LOADING
    flak.rounds -= 1
    flak.rounds_fired += 1
    flak.fired += 1
    flak._gun_cd[barrel] = 60.0/flak._rpm[barrel]
    flak._since[barrel] = 0.0
    flak._heat[barrel] += FlakGuns.HEAT_PER
    v.game.gun_flash(muzzle,dir,0.85,false,true)
    v.game.on_sound(v,muzzle,Game.Sfx.CANNON,false)
    flak._pose_guns()
    return No.OK

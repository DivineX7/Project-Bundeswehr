extends Node

# Metres in the supplied GLB. The gun points along +Z in the source.
const CENTER := Vector3(0,0,-1.436)
const RING := Vector3(0,1.9,-2.80)
const AXLE := Vector3(0,2.489,-2.25)
const TIP := Vector3(0,2.489,5.649)
const DRIVE_LIMIT := 8.0
const TRAVERSE_RATE := 45.0 * PI / 180.0
const ELEVATION_RATE := 22.0 * PI / 180.0
const RAMP_TIME := 0.25
var api
var template: Node3D
var rigs := {}
var artillery_range

func _enum_value(obj, group: String, key: String):
    var script = obj.get_script()
    while script:
        var values = script.get_script_constant_map().get(group)
        if values is Dictionary and values.has(key):
            return values[key]
        script = script.get_base_script()
    return null

var figures
var mark: Texture2D
var saved_marks := {}
var mark_cache := {}
var mark_cmd

func _refresh_marks(cmd):
    if not is_instance_valid(cmd):
        return
    var sheet = cmd.get("_unit_marks")
    if is_instance_valid(sheet):
        sheet.set("_baked_for",0.0)
        if sheet is CanvasItem:
            sheet.queue_redraw()
    var roster = cmd.get("_unit_roster")
    if is_instance_valid(roster) and roster.get("_items") is Array:
        for item in roster._items:
            if is_instance_valid(item) and item is CanvasItem:
                item.queue_redraw()

func _restore_marks():
    for key in saved_marks:
        if mark_cache.get(key)==mark:
            mark_cache[key] = saved_marks[key]
    if not saved_marks.is_empty():
        _refresh_marks(mark_cmd)
    saved_marks.clear()
    mark_cache = {}
    mark_cmd = null

func _sync_marks(game):
    if not mark:
        return
    var cmd = game.get("command") if is_instance_valid(game) else null
    var cache = figures.cache()
    if cmd!=mark_cmd or not is_same(cache,mark_cache):
        _restore_marks()
        if is_instance_valid(cmd):
            figures.prepare()
            cache = figures.cache()
    if not is_instance_valid(cmd) or not cache is Dictionary:
        return
    mark_cmd = cmd
    mark_cache = cache
    var key := "%d|artillery|%d" % [figures.west(),figures.artillery()]
    if cache.get(key)==mark or not cache.get(key) is Texture2D:return
    saved_marks[key] = cache[key]
    cache[key] = mark
    api.log_info("PzH HUD Icon "+key)
    _refresh_marks(cmd)

func _pivot(parent: Node3D, title: String, offset: Vector3) -> Node3D:
    var n := Node3D.new()
    n.name = title
    parent.add_child(n)
    n.position = offset
    return n

func _build(v: Node3D) -> Dictionary:
    var body := _pivot(v,"PzH2000",Vector3.ZERO)
    var source := template.duplicate() as Node3D
    body.add_child(source)
    source.rotation.y += PI
    source.position = -CENTER.rotated(Vector3.UP,PI)
    var turret := _pivot(body,"Turm",(RING-CENTER).rotated(Vector3.UP,PI))
    var gun := _pivot(turret,"Rohrwiege",(AXLE-RING).rotated(Vector3.UP,PI))
    var barrel := _pivot(gun,"Rohr",Vector3.ZERO)
    var muzzle := Marker3D.new()
    barrel.add_child(muzzle)
    muzzle.position.z = AXLE.z-TIP.z
    var breech := Marker3D.new()
    gun.add_child(breech)
    var wheels := []
    var found := {}
    for m in source.find_children("*","MeshInstance3D",true,false):
        var key := str(m.get_parent().name)
        found[key] = true
        if key.begins_with("wheel"):
            var local: Transform3D = body.global_transform.affine_inverse()*m.global_transform
            var box: AABB = local*m.get_aabb()
            var wheel := _pivot(body,key,box.get_center())
            m.reparent(wheel,true)
            wheels.append([wheel,box.size.y*0.5])
        elif key.begins_with("g_turret") or key.begins_with("antenna"):
            m.reparent(turret,true)
        elif key.begins_with("g_cannonbase"):
            m.reparent(gun,true)
        elif key.contains("cannon"):
            m.reparent(barrel,true)
    if wheels.size()!=18 or not found.has_all(["hull","g_turret_pzh2000","g_cannon_l52mk2"]):
        body.free()
        return {}
    return {"body":body,"turret":turret,"pitch_pivot":gun,"barrel":barrel,"wheels":wheels,
        "tip":muzzle,"rear":breech,"last":v.global_position,"prev":v.global_position,
        "heading":v.global_rotation.y,"drive":0.0,"recoil":0.0,
        "yaw_speed":0.0,"pitch_speed":0.0}

func _attach(v,rig):
    if not template:
        template = api.load_gltf("PzH2000.glb")
        if not template:
            api.log_error("PzH2000.glb fehlt oder ist unlesbar")
            return
    var stock := {}
    for m in rig.root.find_children("*","MeshInstance3D",true,false):
        stock[m] = m.layers
    if stock.is_empty():
        return
    var r := _build(v)
    if r.is_empty():
        api.log_error("Unerwartete GLB-Struktur")
        return
    r.v = v
    r.rig = rig
    r.stock = stock
    r.old_tip = rig._muzzle
    r.old_rear = rig._breech
    r.packed = _enum_value(v.launcher,"Stance","PACKED")
    r.packing = _enum_value(v.launcher,"Stance","PACKING")
    if artillery_range:
        artillery_range.apply_to(api,r)
    r.rounds = v.launcher.rounds
    _pose(r,0.0)
    for m in stock:
        m.layers = 0
    rig._muzzle = r.tip
    rig._breech = r.rear
    rigs[v.get_instance_id()] = r
    api.log_info("PzH 2000 montiert auf "+str(v.name))
    _install_loader(r)

var direct_script: Script
var direct_backend
var loader_script: Script

func _install_loader(r):
    var gun = r.v.launcher
    var native = gun.get("crew")
    if not is_instance_valid(native) or not native.has_method("_put_away_men") or native.lost():
        return
    if not loader_script:
        loader_script = api.load_script("internal_crew.gd")
    if not loader_script or native.get_script()!=loader_script.get_base_script():
        api.log_warn("PzH: inkompatible Geschützbedienung")
        return
    var internal = loader_script.new(gun,r.rig)
    if not is_instance_valid(internal):
        return
    internal.firing_state = _enum_value(gun,"State","FIRING")
    var active: bool = gun._stance!=r.packed and gun._stance!=r.packing
    if active:
        internal.deploy(native.lay_yaw)
        internal.lay_elev = native.lay_elev
        internal.want_fire = native.want_fire
    if not native.packed() or native.men.any(func(man): return is_instance_valid(man)):
        native._put_away_men()
    r.native_team = native
    r.internal = internal
    r.first_shot = gun.fired
    r.gun = gun
    r.report_in = 1.0
    r.reports = 0
    # Undo the 0.2.0 pitch written to the launcher on a live reload.
    if gun is Node3D and is_equal_approx(gun.rotation.x,clampf(gun._want_heavy_elev,0.0,1.48)):
        gun.rotation.x = 0.0
    gun.crew = internal
    if not direct_script:
        direct_script = api.load_script("direct.gd")
        var adapter = api.load_script("direct_game.gd")
        if adapter:
            direct_backend = adapter.new()
    if direct_script and direct_backend:
        r.direct = direct_script.new()
        r.direct.setup(api,direct_backend,_enum_value(gun,"State","IDLE"),_enum_value(gun,"Stance","DEPLOYED"))
        api.log_info("PzH 0.3.3 Direktfeuer aktiv %s Sicht=%.1f" % [r.v.name,direct_backend.sight(r.v)])

func _restore_loader(r):
    if not r.has("internal") or not is_instance_valid(r.gun) or r.gun.crew!=r.internal:
        return
    var native = r.native_team
    r.gun.crew = native
    if not is_instance_valid(r.v) or r.v.dead or not r.v.is_inside_tree():
        return
    native.ph = 0
    native.t = 0.0
    native.loaded = false
    native.holding = false
    native.want_fire = false
    native._pulled = false
    if r.internal.deployed():
        native.deploy(r.internal.lay_yaw)

# Accelerate and brake on each axis. Retain velocity across changes of orders.
func _slew(r: Dictionary,key: String,current: float,goal: float,rate: float,dt: float) -> float:
    var gap := angle_difference(current,goal)
    var accel := rate/RAMP_TIME
    var desired := signf(gap)*minf(rate,sqrt(2.0*accel*absf(gap)))
    var speed := move_toward(r[key],desired,accel*dt)
    var step := speed*dt
    if step*gap>=0.0 and absf(step)>=absf(gap):
        r[key] = 0.0
        return goal
    r[key] = speed
    return wrapf(current+step,-PI,PI)

func reload_left(r) -> float:
    if r.has("remote"):return r.remote.left
    var left: float = r.v.launcher._reload_left
    if not r.has("internal"):return maxf(0.0,left)
    var crew = r.internal
    var remaining: float = crew._remaining
    if r.gun.fired!=crew._seen_shots:remaining = r.gun.round_gap()
    return maxf(left,remaining)

func apply_remote(r,dt,snap=false):
    var pose = r.remote
    r.heading = pose.heading if snap else rotate_toward(r.heading,pose.heading,dt*3.0)
    r.body.rotation.y = r.heading-r.v.global_rotation.y
    r.turret.rotation.y = pose.yaw if snap else rotate_toward(r.turret.rotation.y,pose.yaw,dt*TRAVERSE_RATE*1.5)
    r.pitch_pivot.rotation.x = pose.pitch if snap else move_toward(r.pitch_pivot.rotation.x,pose.pitch,dt*ELEVATION_RATE*1.5)

func _pose(r: Dictionary,dt: float):
    var v: Node3D = r.v
    var travel: Vector3 = v.global_position-r.last
    r.last = v.global_position
    var before: float = r.heading
    if r.has("remote"):
        apply_remote(r,dt)
        _animate_chassis(r,dt,travel,before)
        return
    # The M119 can back down the ramp. The tracked hull faces the crest
    # while entering, seated and backing out. Preserve native steering.
    var pit = v.get("pit")
    if is_instance_valid(pit) and figures and figures.on_ramp(v):
        var axis: Vector3 = pit.axis()
        r.heading = rotate_toward(before,atan2(-axis.x,-axis.z),dt*2.0)
    elif travel.slide(Vector3.UP).length_squared()>0.000001:
        r.heading = rotate_toward(before,v.global_rotation.y,dt*2.0)
    r.body.rotation.y = r.heading-v.global_rotation.y
    var line: Vector3 = r.old_tip.global_position-r.old_rear.global_position
    var aim: Vector3 = r.body.global_basis.inverse()*line
    # A towed M119 can point aft when hitched. Stow relative to the tracked hull.
    var stance = v.launcher.get("_stance")
    var target = v.launcher.get("target")
    var travelling: bool = stance != null and (stance == r.packed or stance == r.packing)
    var idle: bool = not (target is Vector3 and target.is_finite()) and not v.has_meta("direct_control")
    if r.has("internal") and target is Vector3 and target.is_finite() and not travelling:
        var toward: Vector3 = (target-r.rear.global_position).slide(Vector3.UP)
        if toward.length_squared()>0.01:
            var elev := clampf(v.launcher._want_heavy_elev,0.0,1.48)
            aim = r.body.global_basis.inverse()*(toward.normalized()*cos(elev)+Vector3.UP*sin(elev))
    var direct:bool = r.has("direct") and not r.direct.direction.is_zero_approx()
    if direct:
        aim = r.body.global_basis.inverse()*r.direct.direction
    elif travelling or idle:
        aim = Vector3.FORWARD
    var flat := Vector2(aim.x,aim.z).length()
    var yaw: float = r.turret.rotation.y
    var goal_yaw := atan2(-aim.x,-aim.z) if flat>0.0001 else yaw
    var goal_pitch := clampf(atan2(aim.y,flat),-0.045,1.48)
    r.turret.rotation.y = _slew(r,"yaw_speed",yaw,goal_yaw,TRAVERSE_RATE,dt)
    r.pitch_pivot.rotation.x = clampf(_slew(r,"pitch_speed",r.pitch_pivot.rotation.x,goal_pitch,ELEVATION_RATE,dt),-0.045,1.48)
    if r.has("internal"):
        r.internal.on_target = not direct and not travelling and not idle and absf(angle_difference(r.turret.rotation.y,goal_yaw))<0.005 and absf(r.pitch_pivot.rotation.x-goal_pitch)<0.005
    if r.has("internal") and not idle and not travelling and r.reports<6:
        r.report_in -= dt
        if r.report_in<=0:
            r.report_in = 5.0
            r.reports += 1
            var g = r.gun
            var c = r.internal
            api.log_info("PzH %s firing=%s owed=%s checks=%s pending=%s masked=%s" % [v.name,c.firing_state,g.owed,c.pull_checks,c.pending_shot(),g.masked_now])
            api.log_info("PzH %s state=%s stance=%s deployed=%s loaded=%s want=%s pulls=%s fired=%s reload=%.2f pitch=%.3f/%.3f" % [v.name,g.get("state"),stance,c.deployed(),c.loaded,c.want_fire,c.pull_count,g.fired,g._reload_left,r.pitch_pivot.rotation.x,g._want_heavy_elev])
    if v.launcher.rounds < r.rounds:
        r.recoil = 0.36
        if r.has("internal") and r.gun.fired-r.first_shot in [1,2]:
            var outside: int = r.internal.men.filter(func(man): return is_instance_valid(man)).size()
            api.log_info("PzH %s Schuss %d, externe Bediener %d" % [v.name,r.gun.fired-r.first_shot,outside])
    r.rounds = v.launcher.rounds
    _animate_chassis(r,dt,travel,before)

func _animate_chassis(r: Dictionary,dt: float,travel: Vector3,before: float):
    r.barrel.position.z = r.recoil
    r.recoil = move_toward(r.recoil,0.0,dt*1.1)
    var dist := travel.dot(-r.body.global_basis.z)
    var turn := angle_difference(before,r.heading)
    for pair in r.wheels:
        pair[0].rotate_x(-(dist+turn*pair[0].position.x)/pair[1])

# Follow native steering. From rest only start on a clear, aligned path in travel mode.
func _drive(r: Dictionary,dt: float):
    var v = r.v
    var step: Vector3 = (v.global_position-r.prev).slide(Vector3.UP)
    r.prev = v.global_position
    var speed := step.length()/dt
    if not v is CharacterBody3D or not v.has_orders() or speed>=DRIVE_LIMIT or v.tracks_dead or v.fuel_dry or v.mobility<=0 or v.net_puppet or v.has_meta("direct_control") or v.get("railed") or v.get("pit") or v.has_meta("manual_driver"):
        r.drive = 0.0
        return
    var left: Vector3 = (v.dest-v.global_position).slide(Vector3.UP)
    if speed<0.25:
        step = -v.global_basis.z.slide(Vector3.UP)
        if r.packed==null or v.launcher.get("_stance")!=r.packed or not left.is_finite() or left.length()<3 or step.normalized().dot(left.normalized())<0.995 or not v.has_method("_corridor_clear") or not v._corridor_clear(v.global_position,v.dest):
            r.drive = 0.0
            return
    if not left.is_finite() or left.length()<3 or left.normalized().dot(step.normalized())<0.65:
        r.drive = 0.0
        return
    var cap := minf(DRIVE_LIMIT*minf(1.0,v.mobility),sqrt(6.0*(left.length()-2.0)))
    r.drive = move_toward(maxf(speed,r.drive),cap,dt*3.0)
    var extra := minf(cap,r.drive)-speed
    if extra>0:
        var hit = v.move_and_collide(step.normalized()*extra*dt)
        if hit:
            r.drive = 0.0
        v.odometer += v.global_position.distance_to(r.prev)
        r.prev = v.global_position

func _valid(r: Dictionary) -> bool:
    return is_instance_valid(r.v) and r.v.is_inside_tree() and not r.v.dead and is_instance_valid(r.body) and is_instance_valid(r.old_tip) and is_instance_valid(r.old_rear) and is_instance_valid(r.v.launcher) and r.v.launcher.get("rig")==r.rig

func step(r,dt,allow_direct: bool):
    var direct: bool = allow_direct and r.has("direct") and not r.v.net_puppet
    if not r.v.net_puppet:
        _drive(r,dt)
    if direct:
        r.direct.update(r,dt)
    _pose(r,dt)
    if direct:
        r.direct.try_fire(r,dt)

func _restore(id):
    var r = rigs[id]
    if is_instance_valid(r.rig):
        if r.rig._muzzle==r.tip:
            r.rig._muzzle = r.old_tip
        if r.rig._breech==r.rear:
            r.rig._breech = r.old_rear
    _restore_loader(r)
    if artillery_range:
        artillery_range.restore(r)
    for m in r.stock:
        if is_instance_valid(m):
            m.layers = r.stock[m]
    if is_instance_valid(r.body):
        r.body.free()
    rigs.erase(id)

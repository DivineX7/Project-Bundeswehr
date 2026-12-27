extends RefCounted

var template: Node3D
var balance
var api
var missile := false

func setup(service, bridge, tow: bool):
    api = service
    balance = bridge
    missile = tow

func prepare() -> bool:
    if is_instance_valid(template):
        return true
    template = api.load_gltf("wiesel_tow_warno.glb" if missile else "wiesel_1_20mm.glb")
    if not template:
        return false
    var parts = ["body","launcher","pedestal"] if missile else ["hull","turret","mount","weapon"]
    for part in parts:
        if not template.find_child(part,true,false):
            template.free()
            return false
    return true

func close():
    if is_instance_valid(template):
        template.free()

func fit(v) -> bool:
    # Never overwrite another mod's vehicle subclass.
    if v.get_script() != Vehicle or not prepare():
        return false
    var base = v.get_node_or_null("Model")
    if not base or not is_instance_valid(v._mg) or not is_instance_valid(v._mg_muzzle):
        return false
    var art = template.duplicate()
    var rig := Rig.new()
    rig.name = "WieselTOW" if missile else "WieselMK20"
    base.add_child(rig)
    rig.build(v, art, missile)
    balance.swap(v, Vehicle, TOW if missile else MK20)
    v.hp = minf(v.hp,v.max_hp()) if v.net_puppet else v.max_hp()
    if is_instance_valid(v.bay):
        if v.bay is Node:
            v.bay.queue_free()
        v.bay = null
    # Bradley supply crates are independent of the Wiesel's own weapon store.
    if is_instance_valid(v.crates):
        v.crates.queue_free()
        v.crates = null
    if v.hull_ammo != null:
        if missile:
            balance.resize_store(v,v.hull_ammo,0,4)
            balance.swap(v.hull_ammo, v.hull_ammo.get_script(), MissileStore)
            v._mg_belt = 0
            v._mg_reload = 0.0
            v._mg_left = 0
        else:
            balance.resize_store(v,v.hull_ammo,maxi(0,400-v.hull_ammo.belt_size(v.kind)),0)
    return true

class Wiesel extends Vehicle:

    func top_speed() -> float:
        return super.top_speed() * 1.25

    func max_hp() -> float:
        return 65.0

    func ricochet_chance(_from: Vector3) -> float:
        return 0.0

    func armour_multiplier(_from: Vector3) -> float:
        return 1.0

    func take_blast(amount: float, from := Vector3.INF, glancing := false, arrive := Vector3.ZERO, glance_dir := Vector3.ZERO) -> void:
        # Use the native knockout path for penetrating anti-armour hits.
        if not glancing and amount >= 72.0:
            amount = maxf(amount, max_hp()*40.0)
        super.take_blast(amount, from, glancing, arrive, glance_dir)

    func _coax_tick(_delta: float, _err: float) -> void:
        pass

# Bradley counts an empty cannon belt as 60% missing even with all four
# missiles on board. Keep the native 10% resupply charge per spent missile.
class MissileStore extends "res://scripts/vehicles/hull_ammo.gd":
    # Native resupply fills the Bradley cannon belt directly, bypassing refill().
    func _load(delta: float) -> void:
        super._load(delta)
        veh._mg_belt = 0

    # Attack orders and network snapshots must only count usable missiles.
    func dry() -> bool:
        return tows <= 0

    func main_frac() -> float:
        return float(tows) / maxi(1, tows_max)

    func missing() -> float:
        return 0.1 * (tows_max - tows)

    func feed() -> int:
        return 0

    func refill(_size: int) -> int:
        return 0

class TOW extends Wiesel:
    func label() -> String:
        return "Wiesel 1 TOW"

    func tow_reload_seconds() -> int:
        # HullReadout uses the host's timer or its replicated value on clients.
        if not hull_ammo or hull_ammo.tows <= 0:
            return 0
        return ceili(maxf(0.0, HullReadout.guns(self).tow))

    func weapon_range() -> float:
        return Vehicle.tow_reach()

    func hull_reach() -> float:
        return weapon_range()

    func _mg_man_in_envelope(_who: Soldier) -> bool:
        return false

    func _mg_fire(_on_hull: Vehicle = null) -> void:
        _mg_left = 0

    func _ifv_hull_ok(v, sight: Vector3, reach: float, minimum: float) -> bool:
        return super._ifv_hull_ok(v,sight,reach,maxf(minimum,Vehicle.TOW_MIN_RANGE))

    func _ifv_fire(_at: Vector3) -> void:
        _mg_left = 0

    func _tow_point() -> Vector3:
        var rig = get_node_or_null("Model/WieselTOW")
        return rig.tip.global_position if rig else super._tow_point()

class MK20 extends Wiesel:
    func label() -> String:
        return "Wiesel 1 MK20"

    func _tow_can() -> bool:
        return false

    func _tow_ready() -> bool:
        return false

    func _fire_tow(_at: Vector3) -> void:
        pass

    func weapon_range() -> float:
        return Vehicle.ifv_gun_reach()*0.9

    func hull_reach() -> float:
        return weapon_range()

    func _ifv_pick_hull(sight: Vector3, reach: float, minimum: float) -> Vehicle:
        return super._ifv_pick_hull(sight,minf(reach,weapon_range()),minimum)

    func _ifv_fire(at: Vector3) -> void:
        if global_position.distance_to(at) > weapon_range()+0.1:
            _mg_left = 0
            return
        var before := _mg_rounds
        super._ifv_fire(at)
        if _mg_rounds != before:
            _mg_cd /= 1.25

class Rig extends Node3D:
    var hull
    var turret := Node3D.new()
    var gun := Node3D.new()
    var tip := Marker3D.new()
    var wheels := []
    var last: Vector3

    func build(v, art, tow):
        hull = v
        last = v.global_position
        for mesh in get_parent().find_children("*","MeshInstance3D",true,false):
            mesh.layers = 0
        for mesh in v.get_children():
            if mesh is MeshInstance3D and mesh.mesh:
                var box: AABB = mesh.transform * mesh.get_aabb()
                if box.size.is_equal_approx(Vector3(0.92,0.03,0.30)) and box.get_center().distance_to(Vector3(0,2.27,2.18)) < 0.05:
                    mesh.layers = 0
            if mesh is CollisionShape3D and mesh.shape is BoxShape3D:
                mesh.shape = mesh.shape.duplicate()
                mesh.shape.size = Vector3(1.86,1.55,3.16)
                mesh.position = Vector3(0,0.88,0)
        if tow:
            build_tow(art)
        else:
            build_mk20(art)
        _process(0.0)

    func build_tow(art):
        add_child(art)
        art.scale = Vector3.ONE * 0.47
        art.rotation.y = PI
        art.position = Vector3(0,0.014,-0.10)
        add_child(turret)
        turret.position = Vector3(0,1.44,0.40)
        turret.add_child(gun)
        gun.position = Vector3(0,0.268,0)
        gun.add_child(tip)
        tip.position = Vector3(0,0,-0.97)
        art.find_child("pedestal",true,false).reparent(turret,true)
        art.find_child("launcher",true,false).reparent(gun,true)
        for mesh in art.find_children("wheel_*","MeshInstance3D",true,false):
            add_wheel(mesh,mesh)

    func build_mk20(art):
        # GLB faces +X. Its meshes share a common origin, so create real pivots.
        var frame := Node3D.new()
        add_child(frame)
        frame.rotation.y = PI/2
        frame.position = Vector3(0,0.014,-0.304)
        frame.add_child(art)
        add_child(turret)
        turret.position = frame.transform * Vector3(-1.07,1.30,0)
        turret.add_child(gun)
        gun.position = frame.transform * Vector3(-0.68,1.61,-0.13) - turret.position
        gun.add_child(tip)
        tip.position = Vector3(0,0,-2.31)
        var mount = art.find_child("mount",true,false)
        var head = art.find_child("turret",true,false)
        mount.reparent(gun,true)
        head.reparent(turret,true)
        for part in art.find_children("wheel*","Node3D",true,false):
            if part is MeshInstance3D or part.get_child_count() == 0:
                continue
            var mesh = part.get_child(0)
            if not mesh is MeshInstance3D:
                continue
            add_wheel(part,mesh)

    func add_wheel(part,mesh):
        var bounds: AABB = global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
        var axle := Node3D.new()
        add_child(axle)
        axle.position = bounds.get_center()
        part.reparent(axle,true)
        wheels.append([axle, maxf(0.1,bounds.size.y/2)])

    func _process(_delta):
        if hull.dead or not is_instance_valid(hull._mg):
            set_process(false)
            return
        turret.rotation.y = hull._mg.rotation.y
        gun.rotation.x = hull._mg_barrel.rotation.x if is_instance_valid(hull._mg_barrel) else hull._mg_pitch
        if is_instance_valid(hull._mg_muzzle):
            hull._mg_muzzle.global_position = tip.global_position
        var travel: float = (hull.global_position-last).dot(hull.global_basis.z)
        last = hull.global_position
        if absf(travel) > 0.00001:
            for wheel in wheels:
                wheel[0].rotate_x(travel/wheel[1])

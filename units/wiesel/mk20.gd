extends RefCounted

var template: Node3D
var balance
var api

func definition(service, bridge) -> Dictionary:
    api = service
    balance = bridge
    return {"id":"bw_wiesel_mk20", "title":"Wiesel 1 MK20", "card":"WIESEL MK20",
        "icon":"wiesel/MK20.png", "note":"Light tracked vehicle with a 20 mm cannon. No passengers or missiles. Experimental: saves with this vehicle cannot be loaded.",
        "kind":Vehicle.Kind.BRADLEY, "tool":CommandLayer.Tool.BRADLEY,
        "price_factor":0.40, "crew":2, "fit":fit}

func prepare() -> bool:
    if is_instance_valid(template):
        return true
    template = api.load_gltf("wiesel/wiesel_1_20mm.glb")
    if not template:
        return false
    for part in ["hull","turret","mount","weapon"]:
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
    rig.name = "WieselMK20"
    base.add_child(rig)
    rig.build(v, art)
    balance.swap(v, Vehicle, MK20)
    v.hp = v.max_hp()
    if is_instance_valid(v.bay):
        if v.bay is Node:
            v.bay.queue_free()
        v.bay = null
    if v.hull_ammo != null:
        balance.resize_store(v,v.hull_ammo,maxi(0,400-v.hull_ammo.belt_size(v.kind)),0)
    return true

class MK20 extends Vehicle:
    func label() -> String:
        return "Wiesel 1 MK20"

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

    func _tow_can() -> bool:
        return false

    func _tow_ready() -> bool:
        return false

    func _fire_tow(_at: Vector3) -> void:
        pass

    func _coax_tick(_delta: float, _err: float) -> void:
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

    func build(v, art):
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
            var bounds: AABB = global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
            var axle := Node3D.new()
            add_child(axle)
            axle.position = bounds.get_center()
            part.reparent(axle,true)
            wheels.append([axle, maxf(0.1,bounds.size.y/2)])
        _process(0.0)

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

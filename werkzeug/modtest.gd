extends SceneTree

class Bay extends RefCounted:
    var dismounting := false
    var _moving := []
    func aboard(): return 4

class SampleVehicle extends Node3D:
    enum Kind {OTHER, BRADLEY}
    var kind := Kind.BRADLEY
    var bay := Bay.new()
    var dead := false
    var _mg: Node3D
    var _mg_barrel: Node3D
    var _mg_muzzle: Node3D
    var vanilla := false
    func _tow_point() -> Vector3:
        if vanilla:
            return _mg.to_global(Vector3(-1.16,0.94,-0.72))
        return get_meta(&"ctd_bmp2_atgm").global_position
    var old: MeshInstance3D

    func build() -> void:
        var model := Node3D.new()
        model.name = "Model"
        add_child(model)
        var sprung := Node3D.new()
        sprung.name = "Sprung"
        model.add_child(sprung)
        old = MeshInstance3D.new()
        old.mesh = BoxMesh.new()
        old.layers = 5
        sprung.add_child(old)
        _mg = Node3D.new()
        _mg.name = "Turret"
        sprung.add_child(_mg)
        _mg_barrel = Node3D.new()
        _mg_barrel.name = "Gun"
        _mg.add_child(_mg_barrel)
        _mg_muzzle = Node3D.new()
        _mg_muzzle.position = Vector3(0,0,-3)
        _mg_barrel.add_child(_mg_muzzle)

class Derived extends SampleVehicle:
    pass

class TestRocket extends Node3D:
    var tow := true
    var net_cosmetic := false
    var shooter: Node3D
    var _from: Vector3

class Api extends RefCounted:
    var models := 0
    var vehicles := []
    var online := false
    var active := true
    var change: Callable
    var folder: String
    func register_setting(_key, setting):
        change = setting.callback
    func get_setting(_key, fallback):
        return fallback
    func get_vehicles():
        return vehicles
    func is_in_match():
        return active
    func is_online_mp():
        return online
    func log_info(msg):
        print(msg)
    func log_warn(msg):
        print("Hinweis ",msg)
    func load_gltf(path):
        models += 1
        var loader := GLTFDocument.new()
        var state := GLTFState.new()
        if loader.append_from_file(folder.path_join(path),state) != OK:
            return null
        return loader.generate_scene(state)

func _initialize():
    call_deferred("_test")

func _test():
    quit(1)
    var api := Api.new()
    api.folder = OS.get_cmdline_user_args()[0]
    var script := GDScript.new()
    script.source_code = FileAccess.get_file_as_string(api.folder.path_join("main.gd"))
    assert(script.reload() == OK)
    var mod = script.new()
    root.add_child(mod)
    mod._mod_init(api)
    var first := Derived.new()
    var second := SampleVehicle.new()
    var untouched := SampleVehicle.new()
    var missing := SampleVehicle.new()
    for v in [first,second,untouched,missing]:
        root.add_child(v)
        api.vehicles.append(v)
        if v != missing:
            v.build()
    var flat = second.get_node("Model")
    second.old.reparent(flat)
    second._mg.reparent(flat)
    flat.get_node("Sprung").free()
    second._mg_barrel.name = "Muzzle"
    second._mg_muzzle.free()
    second._mg_muzzle = second._mg_barrel
    second.vanilla = true
    second.set_meta(&"ctd_bmp2_atgm",second._mg)
    second._mg_barrel = null
    var strip := MeshInstance3D.new()
    strip.mesh = BoxMesh.new()
    strip.mesh.size = Vector3(0.92, 0.03, 0.30)
    strip.position = Vector3(0, 2.27, 2.18)
    strip.layers = 3
    second.add_child(strip)
    var other := strip.duplicate()
    other.position = Vector3.ZERO
    second.add_child(other)
    untouched.kind = SampleVehicle.Kind.OTHER
    assert(mod.is_processing() and mod._wanted)
    api.change.call(false)
    mod._process(0.6)
    assert(first.old.layers == 5 and not mod.is_processing())
    api.change.call(true)
    mod._process(0.6)
    assert(first.old.layers == 0 and second.old.layers == 0)
    assert(strip.layers == 0 and other.layers == 3)
    assert(untouched.old.layers == 5 and api.models == 1 and mod._rigs.size() == 2)
    var turning = mod._rigs[first.get_instance_id()]
    assert(turning.tracks.size()==2)
    var left = turning.tracks[0]
    var right = turning.tracks[1]
    assert(left.wheels.size()+right.wheels.size()==22)
    first.position.z -= 1
    mod._process(0.1)
    assert(is_equal_approx(left.phase,0.48) and is_equal_approx(right.phase,0.48))
    assert(not is_zero_approx(left.wheels[0][0].rotation.x))
    assert(mod._rigs[second.get_instance_id()].tracks[0].paint.uv1_offset==Vector3.ZERO)
    first.rotation.y = 0.1
    mod._process(0.1)
    assert((left.phase-0.48)*(right.phase-0.48)<0)
    var still = left.phase
    first.bay.dismounting = true
    mod._process(0.56)
    assert(is_equal_approx(turning.door.rotation.x,1.47) and left.phase==still)
    first.bay.dismounting = false
    mod._process(0.56)
    assert(is_zero_approx(turning.door.rotation.x))
    first.rotation.y = 0
    first.position.z += 1
    first._mg.rotation.y = 0.83
    first._mg_barrel.rotation.x = 0.4
    mod._process(0.016)
    assert(is_equal_approx(turning.turret.rotation.y,0.83))
    assert(first._mg_muzzle.global_position.is_equal_approx(turning.tip.global_position))
    assert(not first.has_meta(&"ctd_bmp2_atgm"))
    assert(is_equal_approx(turning.gun.rotation.x,0.4))
    assert(is_equal_approx(turning.milan.rotation.x,deg_to_rad(15.0)))
    assert(is_zero_approx(mod._rigs[second.get_instance_id()].gun.rotation.x))
    var flat_rig = mod._rigs[second.get_instance_id()]
    for angle in [-2.4,0.0,1.3,3.0]:
        second._mg.rotation.y = angle
        mod._process(0.016)
        assert(second._mg.position == Vector3.ZERO)
        assert(second._mg_muzzle.global_position.distance_to(flat_rig.tip.global_position) < 0.0001)
        var missile := TestRocket.new()
        root.add_child(missile)
        missile.shooter = second
        missile._from = second._tow_point()
        missile.global_position = missile._from
        var gun_before := second._mg_muzzle.global_transform
        var pivot_before := second._mg.global_transform
        var fx_before = flat_rig.flash_time
        missile.tow = false
        mod._launch(missile,null,null)
        assert(missile.global_position.is_equal_approx(second._tow_point()))
        missile.tow = true
        mod._launch(missile,null,null)
        assert(missile.global_position.is_equal_approx(flat_rig.milan.get_node("MILAN_Exit").global_position))
        assert(second._mg_muzzle.global_transform == gun_before and second._mg.global_transform == pivot_before)
        assert(flat_rig.flash_time == fx_before)
        missile.free()
    first.dead = true
    mod._process(0.016)
    assert(first.old.layers == 5 and second.old.layers == 0)
    assert(first._mg_muzzle.position == Vector3(0,0,-3) and not first.has_meta(&"ctd_bmp2_atgm"))
    api.online = true
    mod._process(0.6)
    assert(second.old.layers == 5 and mod._rigs.is_empty())
    assert(second._mg.position == Vector3.ZERO)
    api.online = false
    mod._process(0.6)
    api.change.call(false)
    assert(second.old.layers == 5 and mod._rigs.is_empty())
    api.change.call(true)
    mod._process(0.6)
    assert(second.old.layers == 0)
    mod._mod_unload()
    assert(strip.layers == 3 and other.layers == 3)
    assert(second.get_meta(&"ctd_bmp2_atgm") == second._mg and second._mg_muzzle.position == Vector3.ZERO)
    assert(second.old.layers == 5 and mod._rigs.is_empty())
    mod.free()
    for v in api.vehicles:
        v.free()
    print("MARDER_MOD_TEST_OK")
    quit(0)

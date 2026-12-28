extends SceneTree

class Bay extends RefCounted:
    var dismounting := false
    var _moving := []
    func aboard(): return 4

class SampleVehicle extends Node3D:
    enum Kind {OTHER, BRADLEY, LEOPARD=7}
    var kind := Kind.BRADLEY
    var bw_mg: Node3D
    var bay := Bay.new()
    var dead := false
    var _mg: Node3D
    var _mg_barrel: Node3D
    var _mg_muzzle: Node3D
    func _tow_point() -> Vector3:
        return _mg.to_global(Vector3(-1.16,0.94,-0.72))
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
    var active := true
    var folder: String
    func get_vehicles():
        return vehicles
    func is_in_match():
        return active
    func log_info(msg):
        print(msg)
    func log_warn(msg):
        print("Warning ",msg)
    func load_audio(path):
        return AudioStreamWAV.load_from_file(folder.path_join(path))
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
    mod._api = api
    mod._wanted = true
    mod._load_drive_audio(api)
    mod._load_shots(api)
    mod._load_ramp_audio(api)
    var leo := SampleVehicle.new()
    leo.kind = SampleVehicle.Kind.LEOPARD
    root.add_child(leo)
    leo.build()
    leo.old.name = "Hull"
    var stock := ShaderMaterial.new()
    stock.shader = Shader.new()
    stock.shader.code = "shader_type spatial; uniform sampler2D albedo_tex;"
    leo.old.mesh.material = stock
    api.vehicles.append(leo)
    mod._paint_vehicle(leo,leo.get_instance_id(),false)
    assert(leo.old.get_active_material(0)!=stock and stock.next_pass==null)
    assert(leo.old.get_active_material(0).next_pass.get_shader_parameter("hull"))
    assert(mod._paint_shader.get_shader_uniform_list().size()==5)
    mod._paint_vehicle(leo,leo.get_instance_id(),false)
    assert(mod._leopards.size()==1)
    mod._clear_leopards({})
    assert(leo.old.get_active_material(0)==stock)
    leo.old.reparent(leo.get_node("Model"))
    leo._mg.reparent(leo.get_node("Model"))
    leo.get_node("Model/Sprung").free()
    mod._paint_vehicle(leo,leo.get_instance_id(),false)
    assert(leo.old.get_active_material(0).next_pass.get_shader_parameter("hull"))
    assert(mod._leopards[leo.get_instance_id()].size()==1)
    var first := Derived.new()
    var second := SampleVehicle.new()
    var untouched := SampleVehicle.new()
    var missing := SampleVehicle.new()
    for v in [first,second,untouched,missing]:
        root.add_child(v)
        api.vehicles.append(v)
        if v != missing:
            v.build()
    var wiesel := SampleVehicle.new()
    root.add_child(wiesel)
    wiesel.build()
    wiesel.set_meta(&"bw_unit_id","bw_wiesel_mk20")
    api.vehicles.append(wiesel)
    var flat = second.get_node("Model")
    second.old.reparent(flat)
    second._mg.reparent(flat)
    flat.get_node("Sprung").free()
    second._mg_barrel.name = "Muzzle"
    second._mg_muzzle.free()
    second._mg_muzzle = second._mg_barrel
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
    mod._toggle(false)
    mod._process(0.6)
    assert(first.old.layers == 5 and not mod.is_processing())
    mod._toggle(true)
    mod._fit(first)
    mod._fit(second)
    mod._process(0.6)
    assert(first.old.layers == 0 and second.old.layers == 0)
    assert(strip.layers == 0 and other.layers == 3)
    assert(untouched.old.layers == 5 and api.models == 4 and mod._rigs.size() == 2)
    assert(wiesel.old.layers == 5 and not mod._rigs.has(wiesel.get_instance_id()))
    var turning = mod._rigs[first.get_instance_id()]
    var painted_hull = turning.art.find_child("Hull",true,false)
    for path in [".","Ramp","Turret","Turret/Gun"]:
        var mat = painted_hull.get_node(path).get_active_material(0)
        assert(mat is ShaderMaterial and mat.get_shader_parameter("finish_map") is Texture2D)
        assert(mat.shader.get_shader_uniform_list().size()==2)
    for path in ["TrackL","TrackR","WheelL0","Turret/MILAN"]:
        assert(painted_hull.get_node(path).get_active_material(0) is StandardMaterial3D)
    assert(mod._shots["20mm"].size()==5 and mod._shots.MG3.size()==8)
    first.bw_mg = first._mg
    for weapon in ["20mm","MG3"]:
        for i in 12:
            mod._shot(weapon,first.get_instance_id())
            var voice = turning.voices[weapon][-1]
            assert(voice.playing and voice.stream.loop_mode==AudioStreamWAV.LOOP_DISABLED)
            assert(voice.stream==mod._shots[weapon][i%mod._shots[weapon].size()])
        assert(turning.voices[weapon].size()<=9)
    assert(turning.tracks.size()==2)
    assert(turning.players.size()==3 and turning.players[0].playing)
    assert(not turning.players[1].playing and not turning.players[2].playing)
    for player in turning.players:
        assert(player.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD)
        assert(player.stream.loop_end>96000 and player.stream.mix_rate==48000)
    var diesel = turning.players[1]
    var chains = turning.players[2]
    var other_rig = mod._rigs[second.get_instance_id()]
    assert(chains!=other_rig.players[2] and chains.stream==other_rig.players[2].stream)
    for i in 90:
        mod._drive(turning,-0.1,0,1.0/60)
    assert(is_equal_approx(db_to_linear(chains.volume_db-diesel.volume_db),0.25))
    var straight: float = chains.volume_db
    for i in 90:
        mod._drive(turning,0.1,-0.02,1.0/60)
    assert(absf(chains.volume_db-straight-3.0)<0.01)
    print("MARDER_DRIVE_DB straight=",straight," corner=",chains.volume_db)
    for i in 90:
        mod._drive(turning,0,0,1.0/60)
    assert(not chains.playing and not diesel.playing and turning.players[0].playing)
    assert(not other_rig.players[2].playing)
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
    assert(chains.playing and turning.steering>0.4)
    assert((left.phase-0.48)*(right.phase-0.48)<0)
    var still = left.phase
    var ramp = turning.ramp_audio
    assert(not ramp.playing and ramp.get_parent()==turning.door)
    assert(mod._ramp_samples.size()==2)
    for clip in mod._ramp_samples.values():
        assert(clip.loop_mode==AudioStreamWAV.LOOP_DISABLED)
        assert(is_equal_approx(clip.get_length(),1.11))
    first.bay.dismounting = true
    mod._process(0.11)
    assert(ramp.playing and ramp.stream==mod._ramp_samples[1])
    assert(not other_rig.ramp_audio.playing)
    ramp.stop()
    mod._process(0.45)
    assert(not ramp.playing)
    mod._process(0.56)
    assert(not ramp.playing)
    assert(is_equal_approx(turning.door.rotation.x,1.47) and left.phase==still)
    first.bay.dismounting = false
    mod._process(0.56)
    assert(is_zero_approx(turning.door.rotation.x))
    assert(ramp.playing and ramp.stream==mod._ramp_samples[-1])
    ramp.stop()
    mod._process(0.1)
    assert(not ramp.playing)
    first.bay._moving.append(1)
    mod._process(0.275)
    assert(ramp.playing and ramp.stream==mod._ramp_samples[1])
    assert(is_equal_approx(turning.open,0.5))
    first.bay._moving.clear()
    first.position.z -= 0.3
    mod._process(0.1)
    assert(ramp.playing and ramp.stream==mod._ramp_samples[-1])
    assert(turning.open<0.5 and turning.open>0.0)
    mod._process(0.18)
    assert(is_zero_approx(turning.open))
    first.position.z += 0.3
    print("MARDER_RAMP_B_OK")
    first.rotation.y = 0
    first.position.z += 1
    first._mg.rotation.y = 0.83
    first._mg_barrel.rotation.x = 0.4
    mod._process(0.016)
    assert(is_equal_approx(turning.turret.rotation.y,0.83))
    assert(first._mg_muzzle.global_position.is_equal_approx(turning.tip.global_position))
    assert(is_equal_approx(turning.gun.rotation.x,0.4))
    assert(is_equal_approx(turning.milan.rotation.x,deg_to_rad(15.0)))
    assert(is_zero_approx(mod._rigs[second.get_instance_id()].gun.rotation.x))
    var flat_rig = mod._rigs[second.get_instance_id()]
    assert(mod._shots.MILAN.size()==1)
    var launch_sound = mod._shots.MILAN[0]
    assert(launch_sound.loop_mode==AudioStreamWAV.LOOP_DISABLED)
    assert(is_equal_approx(launch_sound.get_length(),3.0))
    var launches := 0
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
        missile.net_cosmetic = true
        mod._launch(missile,null,null)
        missile.net_cosmetic = false
        missile.shooter = untouched
        mod._launch(missile,null,null)
        missile.shooter = second
        assert(flat_rig.voices.MILAN.size()==launches)
        mod._launch(missile,null,null)
        mod._launch(missile,null,null)
        launches += 1
        assert(flat_rig.voices.MILAN.size()==launches)
        var voice = flat_rig.voices.MILAN[-1]
        assert(voice.playing and voice.stream==launch_sound)
        assert(voice.global_position.is_equal_approx(missile.global_position))
        assert(flat_rig.voices["20mm"].is_empty() and flat_rig.voices.MG3.is_empty())
        assert(missile.global_position.is_equal_approx(flat_rig.milan.get_node("MILAN_Exit").global_position))
        assert(second._mg_muzzle.global_transform == gun_before and second._mg.global_transform == pivot_before)
        assert(flat_rig.flash_time == fx_before)
        missile.free()
    first.dead = true
    mod._process(0.016)
    assert(not mod._rigs.has(first.get_instance_id()) and second.old.layers == 0)
    assert(not ramp.playing)
    for player in turning.players+turning.voices.MG3+turning.voices["20mm"]:
        assert(not player.playing)
    assert(first._mg_muzzle.position == Vector3(0,0,-3))
    assert(other_rig.players[0].playing)
    mod._restore(second.get_instance_id())
    assert(second.old.layers == 5 and mod._rigs.is_empty())
    assert(second._mg.position == Vector3.ZERO)
    assert(not other_rig.players[0].playing)
    for launcher in flat_rig.voices.MILAN:
        assert(not launcher.playing)
    mod._toggle(false)
    assert(second.old.layers == 5 and mod._rigs.is_empty())
    mod._toggle(true)
    mod._fit(second)
    mod._process(0.6)
    assert(second.old.layers == 0)
    var last_players = mod._rigs[second.get_instance_id()].players
    mod._mod_unload()
    assert(leo.old.get_active_material(0)==stock and mod._leopards.is_empty())
    assert(mod._drive_samples.is_empty() and mod._ramp_samples.is_empty())
    for player in last_players:
        assert(not player.playing)
    assert(strip.layers == 3 and other.layers == 3)
    assert(second._mg_muzzle.position == Vector3.ZERO)
    assert(second.old.layers == 5 and mod._rigs.is_empty())
    mod.free()
    for v in api.vehicles:
        v.free()
    print("MARDER_MOD_TEST_OK")
    quit(0)

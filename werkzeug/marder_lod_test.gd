extends SceneTree

const Fixtures = preload("res://modtest.gd")

func _initialize():
    call_deferred("_test")

func _test():
    var api = Fixtures.Api.new()
    api.folder = OS.get_cmdline_user_args()[0].path_join("bw_fraktion/components/marder_test")
    var script = GDScript.new()
    script.source_code = FileAccess.get_file_as_string(api.folder.path_join("main.gd"))
    assert(script.reload()==OK)
    var mod = script.new()
    root.add_child(mod)
    mod._api = api
    mod._wanted = true
    mod._cooldown = INF
    mod.set_process(false)
    mod._load_drive_audio(api)
    var cam = Camera3D.new()
    root.add_child(cam)
    cam.make_current()
    var v = Fixtures.SampleVehicle.new()
    root.add_child(v)
    v.build()
    mod._fit(v)
    var r = mod._rigs[v.get_instance_id()]
    var other = Fixtures.SampleVehicle.new()
    root.add_child(other)
    other.build()
    other.position.z = 100
    mod._fit(other)
    assert(api.models==4 and mod._geometry.size()==29)
    var counts = [0,0,0]
    for meshes in mod._geometry.values():
        for i in 3:
            assert(meshes[i].get_surface_count()==meshes[0].get_surface_count())
            if i>0: assert(meshes[i]!=meshes[i-1])
            for slot in meshes[i].get_surface_count():
                assert(meshes[i].surface_get_material(slot)==meshes[0].surface_get_material(slot))
                counts[i]+=meshes[i].surface_get_array_index_len(slot)/3
    print("Triangle counts: ", counts)
    assert(counts[0]>counts[1] and counts[1]>counts[2])
    var initial=r.hull.mesh
    var coating=r.hull.get_active_material(0)
    var belt=r.tracks[0].paint
    var muzzle=r.tip.global_transform
    var milan=r.milan.get_node("MILAN_Exit").global_transform
    for step in [[15,0],[34,1],[29,1],[90,2],[80,2],[76,1],[26,0]]:
        cam.position.z=step[0]
        mod._process(0.13)
        assert(r.lod==step[1])
        assert(r.hull.get_active_material(0)==coating and coating is ShaderMaterial)
        assert(r.hull.get_node("TrackL").get_active_material(0)==belt)
        assert(r.tip.global_transform.is_equal_approx(muzzle))
        assert(r.milan.get_node("MILAN_Exit").global_transform.is_equal_approx(milan))
    assert(initial==r.hull.mesh)
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=100
    mod._process(0.13)
    assert(r.lod==2)
    v._mg.rotation.y=1.1
    v._mg_barrel.rotation.x=0.15
    v.position.z-=0.5
    mod._process(0.13)
    assert(is_equal_approx(r.turret.rotation.y,1.1) and is_equal_approx(r.gun.rotation.x,0.15))
    assert(not is_zero_approx(belt.uv1_offset.y))
    v.dead=true
    mod._process(0.13)
    assert(mod._wrecks.size()==1 and mod._rigs.size()==1)
    assert(v.old.layers==0 and not r.art.visible)
    for player in r.players:
        assert(not player.playing)
    var wreck=v.get_node("BundeswehrMarderWreck")
    assert(wreck.is_visible_in_tree() and wreck.find_children("*","MeshInstance3D",true,false).size()==1)
    await process_frame
    v.free()
    mod._update_detail()
    assert(mod._wrecks.is_empty())
    other.dead=true
    mod._restore(other.get_instance_id())
    assert(mod._wrecks.size()==1)
    other.dead=false
    mod._update_detail()
    assert(mod._wrecks.is_empty() and other.old.layers==5)
    mod._fit(other)
    assert(api.models==4 and other.old.layers==0)
    other.dead=true
    mod._process(0.13)
    assert(mod._wrecks.size()==1)
    mod._mod_unload()
    assert(other.old.layers==5 and mod._wrecks.is_empty())
    other.free()
    mod.free()
    cam.free()
    await create_timer(0.30).timeout
    print("MARDER_LOD_WRECK_OK")
    quit()

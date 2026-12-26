extends "res://infantry_test.gd"

func run():
    mod_dir = OS.get_cmdline_user_args()[0].path_join("project_bundeswehr/components/infantry")
    var mod = load_script("main.gd").new()
    root.add_child(mod)
    mod.api = self
    var man := Man.new()
    man.cls.kind = 5
    root.add_child(man)
    man.add_child(man._model)
    men.append(man)
    var carrier := MeshInstance3D.new()
    carrier.name = "RocketCarrier"
    man._model.add_child(carrier)
    var ammo := BoxMesh.new()
    ammo.resource_path = "res://Assets/models/rpg7.glb::spare"
    var slots := []
    for i in 3:
        var spare := MeshInstance3D.new()
        spare.mesh = ammo
        spare.name = "SpareRound%d" % i
        spare.layers = 5
        spare.position.x = (i-1)*.092
        carrier.add_child(spare)
        slots.append(spare)
    var active = {}
    mod._fit_pzf(man,active)
    mod._fit_pzf(man,active)
    assert(mod.reserve_slots.size() == 3 and loads == 1)
    assert(carrier.find_children("PzF3Reserve","MeshInstance3D",true,false).size() == 2)
    for i in 3:
        assert(slots[i].layers == 0 and slots[i].mesh == ammo and slots[i].visible)
        assert(slots[i].position.is_equal_approx(Vector3((i-1)*.092,0,0)))
    var tube = slots[0].get_child(0)
    assert(tube.layers == 5 and tube.mesh == slots[1].get_child(0).mesh)
    var tail: AABB = tube.mesh.get_aabb()
    assert(tail.position.y > -.21 and tail.position.y < -.18)
    assert(tube.get_child(0).mesh == mod.pzf_meshes[&"Rocket"])
    slots[0].hide()
    assert(not tube.is_visible_in_tree() and slots[1].get_child(0).is_visible_in_tree())
    man.cls.kind = 8
    mod.release_unused_launchers({})
    for slot in slots:
        assert(slot.layers == 5 and slot.get_child_count() == 0)
    assert(not slots[0].visible)
    man.cls.kind = 5
    mod._fit_pzf(man,{})
    man.dead = true
    mod.keep_fallen(man,man.cls.kind)
    active.clear()
    mod.update_fallen([0],active)
    mod.release_unused_launchers(active)
    assert(mod.reserve_slots.size() == 3 and slots[1].layers == 0 and slots[1].get_child_count() == 1)
    mod._mod_unload()
    assert(mod.fallen.is_empty() and mod.reserve_slots.is_empty() and not mod.reserve_mesh and slots[1].layers == 5)
    mod.free()
    man.free()
    game.audio.free()
    game.free()
    print("RESERVES_OK")
    quit()

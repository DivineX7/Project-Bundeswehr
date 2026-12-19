extends SceneTree

class VehicleStub extends Node3D:
    var dead := false
    var kind := 99

class Api extends RefCounted:
    var vehicles := []
    var online := false
    func is_in_match(): return true
    func is_online_mp(): return online
    func get_vehicles(): return vehicles

func _initialize():
    call_deferred("_test")

func _test():
    quit(1)
    var script := GDScript.new()
    script.source_code = FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0].path_join("main.gd"))
    assert(script.reload() == OK)
    var mod = script.new()
    root.add_child(mod)
    var api := Api.new()
    mod._api = api
    mod._wanted = true
    var v := VehicleStub.new()
    root.add_child(v)
    api.vehicles.append(v)
    var stock := ShaderMaterial.new()
    stock.shader = Shader.new()
    stock.shader.code = "shader_type spatial; uniform sampler2D albedo_tex;"
    var parts := []
    for path in ["Hull","Turret/Mesh","Turret/GunL/Mesh","Turret/GunR/Mesh","Turret/Radar/Mesh","Turret/Tracker/Mesh","Gear"]:
        var parent: Node = v
        for label in ("Model/Sprung/"+path).split("/"):
            if not parent.has_node(label):
                var child := MeshInstance3D.new() if label in ["Hull","Mesh","Gear"] else Node3D.new()
                child.name = label
                parent.add_child(child)
            parent = parent.get_node(label)
        parent.mesh = BoxMesh.new()
        parent.mesh.material = stock
        parts.append(parent)
    var gear = parts.pop_back()
    v.set_meta(&"ctd_shilka",true)
    assert(not mod._is_gepard(v))
    v.remove_meta(&"ctd_shilka")
    mod._scan()
    mod._scan()
    assert(gear.get_active_material(0)==stock and stock.next_pass==null)
    for part in parts:
        var paint = part.get_active_material(0).next_pass
        assert(paint and paint.get_shader_parameter("hull") == (part.name == &"Hull"))
        assert(is_equal_approx(paint.get_shader_parameter("cross_side"),1.2))
    api.online = true
    mod._scan()
    for part in parts:
        assert(part.get_active_material(0)==stock)
    print("GEPARD OK")
    quit(0)

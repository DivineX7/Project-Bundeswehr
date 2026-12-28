extends SceneTree

class VehicleStub extends Node3D:
    var dead := false
    var kind := 99

func _initialize():
    call_deferred("_test")

func _test():
    quit(1)
    var script := GDScript.new()
    script.source_code = FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0].path_join("main.gd"))
    assert(script.reload() == OK)
    var mod = script.new()
    mod.set_process(false)
    mod._wanted = true
    root.add_child(mod)
    for body in ["Model/Sprung","Model"]:
        check_body(mod,body)
    print("GEPARD OK")
    quit(0)

func check_body(mod,body):
    var v := VehicleStub.new()
    root.add_child(v)
    assert(not mod._is_gepard(v))
    var stock := ShaderMaterial.new()
    stock.shader = Shader.new()
    stock.shader.code = "shader_type spatial; uniform sampler2D albedo_tex;"
    var parts := []
    for path in ["Hull","Turret/Mesh","Turret/GunL/Mesh","Turret/GunR/Mesh","Turret/Radar/Mesh","Turret/Tracker/Mesh","Gear"]:
        var parent: Node = v
        for label in (body+"/"+path).split("/"):
            if not parent.has_node(label):
                var child := MeshInstance3D.new() if label in ["Hull","Mesh","Gear"] else Node3D.new()
                child.name = label
                parent.add_child(child)
            parent = parent.get_node(label)
        parent.mesh = BoxMesh.new()
        parent.mesh.material = stock
        parts.append(parent)
    var gear = parts.pop_back()
    var radar = v.get_node(body+"/Turret/Radar")
    radar.name = "Other"
    assert(not mod._is_gepard(v))
    radar.name = "Radar"
    assert(mod._is_gepard(v))
    for i in 2:
        mod._paint_vehicle(v,v.get_instance_id(),true)
    assert(gear.get_active_material(0)==stock and stock.next_pass==null)
    for part in parts:
        var paint = part.get_active_material(0).next_pass
        assert(paint and paint.get_shader_parameter("hull") == (part.name == &"Hull"))
        assert(is_equal_approx(paint.get_shader_parameter("cross_side"),1.2))
    mod._clear_leopards({})
    for part in parts:
        assert(part.get_active_material(0)==stock)
    v.free()

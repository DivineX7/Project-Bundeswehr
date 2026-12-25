extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var file := OS.get_cmdline_user_args()[0]
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var error := doc.append_from_file(file, state)
    if error != OK:
        push_error(error_string(error))
        quit(1)
        return
    var model := doc.generate_scene(state)
    root.add_child(model)
    var h := model.find_child("Hull",true,false) as MeshInstance3D
    if h == null or not h.has_node("Turret/Gun/Muzzle") or not h.has_node("Turret/MILAN/MILAN_Exit"):
        push_error("Missing GLB components")
        quit(1)
        return
    var t := h.get_node("Turret") as MeshInstance3D
    var g := t.get_node("Gun") as MeshInstance3D
    var m := t.get_node("MILAN") as MeshInstance3D
    var tip := g.get_node("Muzzle") as Node3D
    var exit_point := m.get_node("MILAN_Exit") as Node3D
    var hull_transform := h.global_transform
    var origin := tip.global_position
    var other := exit_point.global_position
    var surfaces := 0
    var faces := 0
    for part in model.find_children("*","MeshInstance3D",true,false):
        var mesh = part.mesh
        for surface in range(mesh.get_surface_count()):
            surfaces += 1
            faces += mesh.surface_get_array_index_len(surface) / 3
            var mat := mesh.surface_get_material(surface) as StandardMaterial3D
            if not mat or (mat.resource_name != "Halterung" and not mat.albedo_texture):
                push_error("Missing material")
                quit(1)
                return
    g.rotation_degrees.x = 10
    var ok := tip.global_position.y > origin.y and exit_point.global_position.is_equal_approx(other)
    g.rotation.x = 0
    m.rotation_degrees.x = 8
    ok = ok and exit_point.global_position.y > other.y and tip.global_position.is_equal_approx(origin)
    m.rotation.x = 0
    t.rotation_degrees.y = 90
    ok = ok and tip.global_position.distance_to(origin) > 1.0 and exit_point.global_position.distance_to(other) > 0.1
    ok = ok and h.global_transform.is_equal_approx(hull_transform) and faces == 19045 and surfaces == 30
    print("GODOT_CHECK=",ok," surfaces=",surfaces," triangles=",faces," hull=",h.get_aabb().size)
    model.free()
    quit(0 if ok else 1)

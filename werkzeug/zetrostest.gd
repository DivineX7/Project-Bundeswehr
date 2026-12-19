extends Node
func _mod_init(api):
    if "--zetros-test" in OS.get_cmdline_user_args(): check.call_deferred(api)

func check(api):
    var mod = api.get_se().get_node("Mod_bundeswehr/Mod_bundeswehr_zetros")
    var v = Vehicle.new()
    v.kind = Vehicle.Kind.TRUCK
    v.team = 0
    v._build_visual()
    v.process_mode = Node.PROCESS_MODE_DISABLED
    add_child(v)
    var model = v.get_node("Model")
    api.log_info(str("model ",model.transform," eligible ",mod._eligible(v)," template ",mod.template))
    for n in model.get_children():
        api.log_info(str(n.name," ",n.transform if n is Node3D else ""))
    var bounds = AABB()
    for m in model.find_children("*","MeshInstance3D",true,false):
        var box = v.global_transform.affine_inverse()*m.global_transform*m.get_aabb()
        bounds = bounds.merge(box)
    api.log_info(str("bounds ",bounds))
    mod._attach(v)
    var r = mod.rigs[v.get_instance_id()]
    api.log_info(str("Radius ",r.radius," actual ",r.wheels[0].global_position.y," mark ",mod.bridge.active_mark))
    var box2 = AABB()
    for mesh in r.art.find_children("*","MeshInstance3D",true,false):
        box2 = box2.merge(mesh.global_transform*mesh.get_aabb())
    api.log_info(str("Zetros dimensions ",box2))
    v.position.z -= r.radius
    mod._animate(r,.02)
    for w in r.wheels:
        api.log_info(str(w.name," ",w.global_position," rotation ",w.rotation))
    v.position.z += r.radius
    mod._animate(r,.02)
    api.log_info(str("reverse ",r.roll))
    v.rotate_y(.04)
    v.position.z -= .4
    mod._animate(r,.05)
    api.log_info(str("steer ",r.steer," rear ",r.wheels[2].rotation))
    mod._remove(v.get_instance_id())
    v.team=1
    api.log_info(str("other ",mod._eligible(v)))
    v.team=0
    v.kind=Vehicle.Kind.AMMO
    api.log_info(str("ammo ",mod._eligible(v)))
    v.kind=Vehicle.Kind.TRUCK
    v.set_meta(&"open_bed",true)
    api.log_info(str("open ",mod._eligible(v)))
    v.queue_free()
    api.log_info("TEST_DONE")
    get_tree().quit()

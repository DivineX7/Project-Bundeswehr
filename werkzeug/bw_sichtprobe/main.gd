extends Node
var api
var folder
var last = ""
var next = 0
var busy = false
var status = ""
var min_yaw = 10.0
var max_yaw = -10.0
var min_pitch = 10.0
var max_pitch = -10.0

func _mod_init(a):
    api = a
    process_mode = Node.PROCESS_MODE_ALWAYS
    folder = OS.get_executable_path().get_base_dir().path_join("Bundeswehr-Prototyp/Spieltest")
    report("Sichtprobe geladen")

func report(msg):
    var file = FileAccess.open(folder.path_join("Status.txt"),FileAccess.WRITE)
    if file:
        file.store_line(str(Time.get_ticks_msec()) + " " + msg)
        file.close()
    print("[Sichtprobe] ",msg)

func _process(_delta):
    if Time.get_ticks_msec() < next or busy:
        return
    next = Time.get_ticks_msec()+300
    var g = api.get_game()
    var mod = api.get_se().get_node_or_null("Mod_bundeswehr_marder_test")
    var sandbox = is_instance_valid(g) and api.is_in_match() and not api.is_online_mp() and g.get("cfg") != null and int(g.cfg.mode)==MatchConfig.Mode.SANDBOX and is_instance_valid(g.get("arena")) and not g.match_over
    var note = str("Sandbox=",sandbox," Mod=",is_instance_valid(mod))
    var v = null
    if sandbox:
        var units = api.get_vehicles()
        var n = 0
        for u in units:
            if is_instance_valid(u) and not u.dead and u.kind == Vehicle.Kind.BRADLEY:
                n += 1
                if v == null: v = u
        note += str(" Vehicles=",units.size()," Bradley=",n)
    if mod != null:
        note += str(" wanted=",mod._wanted," rigs=",mod._rigs.size())
    if v != null:
        var uid = v.get_instance_id()
        note += str(" ID=",uid," pos=",v.global_position," visible=",v.is_visible_in_tree()," scale=",v.global_basis.get_scale())
        var cam = get_viewport().get_camera_3d()
        if cam:
            note += str(" screen=",cam.unproject_position(v.global_position).round()," camera=",cam.global_position.round())
        if mod and mod._rigs.has(uid):
            var r = mod._rigs[uid]
            var active = 0
            for m in r.old:
                if is_instance_valid(m) and m.layers: active += 1
            min_yaw = min(min_yaw,r.yaw.rotation.y)
            max_yaw = max(max_yaw,r.yaw.rotation.y)
            min_pitch = min(min_pitch,r.barrel.rotation.x)
            max_pitch = max(max_pitch,r.barrel.rotation.x)
            note += str(" visible=",r.art.is_visible_in_tree()," scale=",r.art.global_basis.get_scale()," stock=",active,"/",r.old.size()," yaw=",r.yaw.rotation.y,"/",r.turret.rotation.y," pitch=",r.barrel.rotation.x,"/",r.gun.rotation.x," ranges=",max_yaw-min_yaw,"/",max_pitch-min_pitch)
    if note != status:
        report(note)
        status = note
    var path = folder.path_join("probe.txt")
    if not sandbox or not FileAccess.file_exists(path): return
    var req = FileAccess.get_file_as_string(path).strip_edges()
    if req == last: return
    last = req
    var cmd = req.get_slice(" ",0)
    if cmd == "reload" and mod:
        var se = api.get_se()
        se.unload_mod("bundeswehr_marder_test")
        se._load_single_mod(se.mods["bundeswehr_marder_test"])
    if v == null: return
    if mod and cmd in ["on","off"]:
        mod._toggle(cmd=="on")
    if cmd == "tree":
        var f = FileAccess.open(folder.path_join("Baum.txt"),FileAccess.WRITE)
        f.store_line(v.get_tree_string_pretty())
        for m in v.find_children("*","MeshInstance3D",true,false):
            f.store_line(str(v.get_path_to(m)," ",m.layers," ",m.is_visible_in_tree()," ",v.global_transform.affine_inverse()*m.global_transform*m.get_aabb()))
        f.close()
    if cmd in ["Marder","Bradley","Seite","Fahrt","Test","Blick"]:
        busy = true
        var sub = SubViewport.new()
        sub.size = Vector2i(1280,760)
        sub.world_3d = v.get_world_3d()
        sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
        add_child(sub)
        var eye = Camera3D.new()
        sub.add_child(eye)
        var offset = Vector3(8,5.6,-7.8)
        if cmd == "Seite": offset = Vector3(-11,3.8,1.8)
        if cmd == "Blick": offset = Vector3(-6,5,-10)
        eye.global_position = v.global_transform * offset
        eye.look_at(v.global_transform*Vector3(0,1.35,0))
        eye.fov = 32
        eye.make_current()
        for i in 5: await RenderingServer.frame_post_draw
        var result = sub.get_texture().get_image().save_png(folder.path_join(cmd+".png"))
        var game_result = get_tree().root.get_texture().get_image().save_png(folder.path_join(cmd+"-Spiel.png"))
        var proof = FileAccess.open(folder.path_join(cmd+".txt"),FileAccess.WRITE)
        proof.store_line(note)
        proof.close()
        print("[Sichtprobe] ",cmd," png=",result,", ",game_result)
        sub.queue_free()
        busy = false

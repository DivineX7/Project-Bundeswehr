extends Node

const TITLE = "NH90 TTH"
var mg3 := {}
var api
var game
var template
var rigs := {}

func _mod_init(a):
    api = a
    var bridge = api.load_script("game.gd")
    var model = api.load_script("mg3.gd")
    if bridge and model:
        mg3 = model.new().build()
        game = bridge.new()
        template = _prepare(api.load_gltf("NH90.glb"))
    if not template:
        api.log_warn("NH90 TTH nicht verfügbar. UH-60 bleibt aktiv.")

func _prepare(source):
    if not source: return null
    var art := Node3D.new()
    art.name = "BundeswehrNH90"
    art.add_child(source)
    # +X to -Z, wheels at ground level, mast above the vehicle origin.
    source.rotation.y = PI / 2
    source.position = Vector3(0, .028, -.558114)
    for key in ["Helice_Ls_1_3", "Helice_Ls_2_6"]:
        var blade = source.find_child(key, true, false)
        if not blade:
            art.free()
            return null
        # Preserve the imported basis below a pivot aligned with the flight axes.
        var pose = blade.transform
        var parent = blade.get_parent()
        while parent != art:
            pose = parent.transform * pose
            parent = parent.get_parent()
        var pivot := Node3D.new()
        pivot.name = "MainRotor" if key == "Helice_Ls_1_3" else "TailRotor"
        pivot.position = pose.origin
        art.add_child(pivot)
        blade.owner = null
        for part in blade.find_children("*", "", true, false):
            part.owner = null
        blade.get_parent().remove_child(blade)
        pivot.add_child(blade)
        blade.transform = Transform3D(pose.basis, Vector3.ZERO)
    return art

func _eligible(v):
    return is_instance_valid(v) and v.is_inside_tree() and not v.get("dead") \
        and not v.has_meta("ctd_recon") and not v.has_meta("ctd_airframe") and game.matches(v)

func _fit_guns(art, door):
    var mounts := []
    if not is_instance_valid(door) or not door.get("guns") is Array: return mounts
    for gun in door.guns:
        var root = gun.get("root")
        var cradle = gun.get("cradle")
        var muzzle = gun.get("muzzle")
        if not is_instance_valid(root) or not is_instance_valid(cradle) or not is_instance_valid(muzzle) or not gun.has("rest"):
            continue
        var side = signf(gun.rest.origin.x)
        if side == 0: side = signf(-gun.rest.basis.z.x)
        var panel = art.find_child("Doorl_9" if side < 0 else "Doorr_10",true,false)
        if not panel: continue
        # The glass is a separate mesh in each sliding door.
        var glass = panel.get_node_or_null("Object_17" if side < 0 else "Object_20")
        if not glass: continue
        var center = glass.to_global(glass.get_aabb().get_center())
        var parent = root.get_parent()
        var body = mg3.body.duplicate()
        var base = mg3.base.duplicate()
        cradle.add_child(body)
        root.add_child(base)
        mounts.append({"gun":gun, "pose":root.transform, "rest":gun.rest,
            "tip":muzzle.transform, "body":body, "base":base})
        glass.visible = false
        var outward = art.global_basis * Vector3(side,0,0)
        root.position = parent.to_local(center + outward*.06)
        root.scale = Vector3.ONE * outward.length() / parent.global_basis.x.length()
        gun.rest = Transform3D(gun.rest.basis.orthonormalized().scaled(root.scale),root.position)
        # The front rim is the most forward point of the MG3 mesh.
        var end = body.to_global(Vector3(0, .022, body.get_aabb().position.z))
        muzzle.position = muzzle.get_parent().to_local(end)
    return mounts

func _attach(v):
    var f = v.get("heli")
    if not is_instance_valid(f) or not is_instance_valid(f.get("_rotor")) or not is_instance_valid(f.get("_tail")):
        return
    var stock = f._rotor.get_parent()
    if not stock: return
    var art = template.duplicate()
    var main = art.get_node("MainRotor")
    var tail = art.get_node("TailRotor")
    if f.get("mast_y") is float and f.mast_y > 0:
        art.scale *= f.mast_y / main.position.y
    var hidden := {}
    var meshes = stock.find_children("*", "VisualInstance3D", true, false)
    # Replace the UH-60 geometry while keeping the native aiming nodes.
    var door = f.get("door_gun")
    var effects := {}
    if is_instance_valid(door) and door.get("guns") is Array:
        for gun in door.guns:
            var muzzle = gun.get("muzzle")
            if is_instance_valid(muzzle):
                effects[muzzle] = true
                for effect in muzzle.find_children("*", "VisualInstance3D", true, false):
                    effects[effect] = true
            var mount = gun.get("root")
            if not is_instance_valid(mount): continue
            if mount is GeometryInstance3D: meshes.append(mount)
            meshes.append_array(mount.find_children("*", "GeometryInstance3D", true, false))
    if v.get("_mark_plates") is Array:
        meshes.append_array(v._mark_plates)
    for m in meshes:
        if is_instance_valid(m) and m.layers and not effects.has(m):
            hidden[m] = m.layers
            m.layers = 0
    stock.add_child(art)
    var mounts = _fit_guns(art, door)
    rigs[v.get_instance_id()] = {"v":v, "f":f, "art":art, "main":main, "tail":tail,
        "hidden":hidden, "title":f.airframe_name, "mounts":mounts}
    f.airframe_name = TITLE

func _remove(id):
    var r = rigs[id]
    for item in r.mounts:
        if is_instance_valid(item.base): item.base.free()
        if is_instance_valid(item.body): item.body.free()
        if is_instance_valid(item.gun.root):
            item.gun.root.transform = item.pose
            item.gun.rest = item.rest
        if is_instance_valid(item.gun.muzzle): item.gun.muzzle.transform = item.tip
    for m in r.hidden:
        if is_instance_valid(m) and m.layers == 0:
            m.layers = r.hidden[m]
    if is_instance_valid(r.f) and r.f.airframe_name == TITLE:
        r.f.airframe_name = r.title
    if is_instance_valid(r.art): r.art.free()
    rigs.erase(id)

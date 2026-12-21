extends RefCounted

# Visual mount points from the bundle. Keep the existing crew, movement,
# reload timers, ammunition, weapon classes and projectile simulation.
func patria(p,v):
    var stock = v.get_node_or_null("Model")
    if not stock or (not stock is GeometryInstance3D and stock.find_children("*","MeshInstance3D",true,false).is_empty() and stock.find_children("*","MultiMeshInstance3D",true,false).is_empty()):
        stock = v
    var body = stock.get_node_or_null("Sprung")
    if not body: body = stock
    var hidden := {}
    var nodes = stock.find_children("*","GeometryInstance3D",true,false)
    if stock is GeometryInstance3D: nodes.append(stock)
    if v.get("_mark_plates") is Array: nodes.append_array(v._mark_plates)
    for m in nodes:
        if not is_instance_valid(m) or not (m is MeshInstance3D or m is MultiMeshInstance3D): continue
        var path = str(v.get_path_to(m)).to_lower()
        if "bundeswehrpatria" in path or "crates/" in path or "passenger" in path or "effect" in path or "muzzleflash" in path: continue
        if m.layers: hidden[m] = m.layers
    if hidden.is_empty(): return
    var art = p.models[0].duplicate()
    art.name = "BundeswehrPatria"
    var wheel_set = p.wheels.batch(art)
    body.add_child(art)
    for m in hidden: m.layers = 0
    var yaw = v.get("_mg") as Node3D
    if not yaw: yaw = body.find_child("Turret",true,false) as Node3D
    if yaw and art.is_ancestor_of(yaw): yaw = null
    var barrel = v.get("_mg_barrel") as Node3D
    if not barrel and yaw: barrel = yaw.get_node_or_null("Gun")
    var muzzle = v.get("_mg_muzzle") as Node3D
    if not muzzle and yaw: muzzle = yaw.find_child("Muzzle",true,false) as Node3D
    var r = {"v":v,"art":art,"hidden":hidden,"wheels":wheel_set,"pose":v.global_transform,
        "turret":art.get_node("Turret"),"gun":art.get_node("Turret/Gun"),"tip":art.get_node("Turret/Gun/Muzzle"),
        "yaw":yaw,"barrel":barrel,"muzzle":muzzle,"original":muzzle.position if muzzle else null,
        "ramp":art.get_node("Ramp"),"hold":0.0,"count":-1,"roll":0.0,"steer":0.0,"lod":0}
    r.voices = []
    r.sequence = 0
    v.set_meta(&"_bw_patria_title", p.TITLE)
    v.set_meta(&"_bw_patria_hmg", p._play_shot.bind(v.get_instance_id()))
    r.sound_logged = false
    r.sound_delay = 0.6
    p.rigs[v.get_instance_id()] = r
    detail(p,r)

func detail(p,r):
    var cam = r.v.get_viewport().get_camera_3d()
    if not cam: return
    var distance = cam.global_position.distance_to(r.v.global_position)
    if cam.projection == Camera3D.PROJECTION_ORTHOGONAL: distance = cam.size
    var lod = 0 if distance < (32 if r.lod==0 else 28) else (1 if distance < (85 if r.lod<2 else 78) else 2)
    if r.lod == lod: return
    var model = p.models[lod]
    r.art.mesh = model.mesh
    for path in ["Ramp","Turret","Turret/Gun"]:
        r.art.get_node(path).mesh = model.get_node(path).mesh
    r.wheels.multimesh.mesh = model.get_node("WheelR1").mesh
    r.lod = lod

func tiger(p,v):
    var f = v.get("heli")
    if not v.is_inside_tree() or not is_instance_valid(f) or not is_instance_valid(f.get("_rotor")) or not is_instance_valid(f.get("_muzzle")):
        return
    var stock = f._rotor.get_parent()
    var art = p.template.duplicate()
    var r = {"v":v,"f":f,"art":art,"layers":{},
        "gun":art.get_node("Chin/MG"),"main":art.get_node("MainRotor"),
        "tail":art.get_node("TailRotor"),"name":f.airframe_name}
    var meshes = stock.find_children("*","VisualInstance3D",true,false)
    if v.get("_mark_plates") is Array:
        meshes.append_array(v._mark_plates)
    for mesh in meshes:
        if is_instance_valid(mesh) and mesh.layers:
            r.layers[mesh] = mesh.layers
            mesh.layers = 0
    stock.add_child(art)
    if f.get("mast_y") is float and f.mast_y>0:
        art.scale *= f.mast_y/r.main.position.y
    p._launchers(r,stock)
    p.rigs[v.get_instance_id()] = r
    f.airframe_name=p.TITLE
    for field in ["cannon_sfx","cannon_sound"]:
        if f.get(field) is int:
            r[field]=f.get(field)
            f.set(field,p.game.hmg_sound())

func turn_tiger(r):
    var f=r.f
    if is_instance_valid(f._rotor):r.main.rotation.y=f._rotor.rotation.y
    if is_instance_valid(f._tail):r.tail.rotation.x=f._tail.rotation.x
    if is_instance_valid(f._muzzle):
        r.gun.global_basis=f._muzzle.global_basis.orthonormalized().scaled(Vector3.ONE*r.art.global_basis.x.length())

func remove_tiger(p,id):
    var r=p.rigs[id]
    p.rigs.erase(id)
    for node in r.launchers:
        if is_instance_valid(node):node.position=r.launchers[node]
    if is_instance_valid(r.art):r.art.free()
    for mesh in r.layers:
        if is_instance_valid(mesh) and mesh.layers==0:mesh.layers=r.layers[mesh]
    if is_instance_valid(r.f):
        r.f.airframe_name=r.name
        for field in ["cannon_sfx","cannon_sound"]:
            if r.has(field):r.f.set(field,r[field])

func artillery(p,v):
    var launcher=v.get("launcher")
    var rig=launcher.get("rig") if is_instance_valid(launcher) else null
    if not is_instance_valid(rig) or not rig.has_method("hitch_now") or not rig.valid() or not is_instance_valid(rig.get("_muzzle")) or not is_instance_valid(rig.get("_breech")):return

    var stock := {}
    for m in rig.root.find_children("*","MeshInstance3D",true,false):
        stock[m] = m.layers
    if stock.is_empty():
        return
    var r = p._build(v)
    if r.is_empty():
        p.failed = true
        p.api.log_error("Unerwartete GLB-Struktur")
        return
    r.v = v
    r.rig = rig
    r.stock = stock
    r.old_tip = rig._muzzle
    r.old_rear = rig._breech
    r.rounds = v.launcher.rounds
    r.packed = p._enum_value(v.launcher,"Stance","PACKED")
    r.packing = p._enum_value(v.launcher,"Stance","PACKING")
    p._pose(r,0.0)
    for m in stock:
        m.layers = 0
    rig._muzzle = r.tip
    rig._breech = r.rear
    p.rigs[v.get_instance_id()] = r

func mars(p,v):
    var model = v.get_node_or_null("Model")
    if not is_instance_valid(v.launcher) or not is_instance_valid(v.launcher.get("_muzzle")):return
    if not model: return
    var hidden := {}
    for mesh in model.find_children("*","MeshInstance3D",true,false):
        if mesh.layers: hidden[mesh] = mesh.layers
    if hidden.is_empty(): return
    var art = p.template.duplicate()
    art.name = "MARS"
    model.add_child(art)
    art.rotation.y = PI
    var ring = art.find_child("Ring",true,false)
    var rack = art.find_child("Rack",true,false)
    var yaw = p._pivot(art,"Drehkranz",Vector3(0,1.15,-1.5))
    var pitch = p._pivot(yaw,"Wiege",Vector3(0,.05,-1.1))
    ring.reparent(yaw,true)
    rack.reparent(pitch,true)
    var wheels := []
    for i in 6:
        var w = art.find_child("Roll"+str(i),true,false)
        var center = w.transform * w.get_aabb().get_center()
        var axle = p._pivot(art,"Achse"+str(i),center)
        w.reparent(axle,true)
        wheels.append(axle)
    var arms := []
    for side in [-.84,.84]:
        var arm := MeshInstance3D.new()
        var box := BoxMesh.new()
        box.size = Vector3(.13,.13,1)
        box.material = ring.mesh.surface_get_material(0)
        arm.mesh = box
        yaw.add_child(arm)
        arm.position.x = side
        arms.append(arm)
    for mesh in hidden: mesh.layers = 0
    var r = {"v":v,"art":art,"hidden":hidden,"wheels":wheels,"arms":arms,"yaw":yaw,"pitch":pitch,"prev":v.global_position,"gun":v.launcher}
    r.old_tip = v.launcher._muzzle.transform
    p.rigs[v.get_instance_id()] = r
    p._animate(r,0.0)

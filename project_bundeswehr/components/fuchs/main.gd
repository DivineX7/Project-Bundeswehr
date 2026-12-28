extends Node

const SIZE = 0.87
var api
var template
var rigs := {}
var kinds := {}

func _apc(v):
    var script = v.get_script()
    if not kinds.has(script):
        var base = script
        kinds[script] = -1
        while base:
            var values = base.get_script_constant_map().get("Kind",{})
            if values.has("APC"):
                kinds[script] = values.APC
                break
            base = base.get_base_script()
    return kinds[script] >= 0 and v.get("kind")==kinds[script]

func _attach(v):
    var model = v.get_node_or_null("Model")
    var ammo = not _apc(v)
    var body = model
    if not ammo and model and model.has_node("Sprung/Hull"):
        body = model.get_node("Sprung")
    if not body or (not ammo and not body.has_node("Hull")):
        return
    var art = template.duplicate()
    var parts := {}
    for part in art.find_children("*","Node3D",true,false):
        parts[part.name] = part
    var wheels := []
    for i in range(1,7):
        var axle = parts.get("Axle"+str(i))
        var roll = parts.get("Roll"+str(i))
        if not axle or not roll:
            art.free()
            return
        wheels.append([axle,roll,axle.position.x*SIZE, [1.0,0.51,0.0][(i-1)/2]])
    for key in ["DoorL","DoorR"]:
        if not parts.has(key):
            art.free()
            return
    var hidden := {}
    for m in model.find_children("*","MeshInstance3D",true,false):
        if m.layers:
            hidden[m] = m.layers
    if not ammo:
        for m in v.get_children():
            if m is MeshInstance3D and m.mesh and m.get_aabb().size.is_equal_approx(Vector3(.04,.15,.62)):
                hidden[m] = m.layers
    art.name = "BundeswehrFuchs"
    art.scale = Vector3.ONE*SIZE
    body.add_child(art)
    for m in hidden:
        m.layers = 0
    rigs[v.get_instance_id()] = {"v":v,"art":art,"ammo":ammo,
        "parts":parts,"hidden":hidden,"wheels":wheels,
        "pose":v.global_transform,"hold":0.0,"count":-1,"open":0.0,"transfer":null,"ramp":body.get_node_or_null("Ramp")}
    api.log_info("TPz Fuchs visual replacement active on %s %s" % ["Ammo Truck" if ammo else "Utility Vehicle",v.get_instance_id()])

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    for m in r.hidden:
        if is_instance_valid(m):
            m.layers = r.hidden[m]
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

# Utility jobs store casualties and prisoners separately from bay.aboard().
# Observe transitions only. A parked, loaded vehicle should still close.
func _size_of(items) -> int:
    return items.size() if items is Array or items is Dictionary else 0

func _utility_doors(r):
    var u = r.v.get("utility")
    if not is_instance_valid(u):
        r.transfer = null
        return
    var bearer = u.get("bearer")
    var helper := is_instance_valid(bearer)
    var incoming = u.get("coming")
    var state := Vector4i(_size_of(u.get("wounded")), _size_of(u.get("prisoners")),
        int(helper), _size_of(incoming))
    if r.transfer != null and r.transfer != state:
        r.hold = 1.8
        api.log_info("Fuchs %s transfer: wounded=%d prisoners=%d helper=%d incoming=%d" %
            [r.v.get_instance_id(),state.x,state.y,state.z,state.w])
    r.transfer = state
    if helper or state.w > 0:
        r.hold = maxf(r.hold,0.8)

func _animate(r,dt:float):
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2:
        travel = 0
        turn = 0
    var steer := clampf(atan(turn*3.55/travel),-.55,.55) if absf(travel)>.0001 else 0.0
    for w in r.wheels:
        w[0].rotation.y = move_toward(w[0].rotation.y,steer*w[3],dt*3.0)
        w[1].rotate_x(-(travel+turn*w[2])/(.60*SIZE))
    if r.ammo: return
    var p = r.parts
    var bay = r.v.get("bay")
    r.hold = maxf(0,r.hold-dt)
    if is_instance_valid(bay):
        var count = bay.aboard() if bay.has_method("aboard") else -1
        var moving = bay.get("_moving")
        if bay.get("dismounting") or ((moving is Array or moving is Dictionary) and not moving.is_empty()) or (r.count>=0 and count!=r.count):
            r.hold = 1.5
        r.count = count
    _utility_doors(r)
    # The stock APC ramp is upright with an identity basis when closed.
    if is_instance_valid(r.ramp) and r.ramp.basis.orthonormalized().get_rotation_quaternion().angle_to(Quaternion.IDENTITY) > 0.05:
        r.hold = maxf(r.hold,0.8)
    if absf(travel)>maxf(.01,dt*.65) or absf(turn)>dt*0.3:
        r.hold = 0
    r.open = move_toward(r.open,1.0 if r.hold>0 else 0.0,dt*1.6)
    p.DoorR.rotation.y = smoothstep(0,1,r.open)*1.85
    p.DoorL.rotation.y = -p.DoorR.rotation.y

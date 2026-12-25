extends Node

const WHEELS = ["FrontLeft","FrontRight","RearLeft","RearRight"]
var api
var bridge
var template
var rigs := {}

func _eligible(v):
    return is_instance_valid(v) and v is Node3D and v.is_inside_tree() and not v.get("dead") and bridge.matches(v)

func _attach(v):
    var model = v.get_node_or_null("Model")
    if not model or not _eligible(v): return
    var art = template.duplicate()
    art.name = "BundeswehrZetros"
    var wheels = []
    for part in WHEELS:
        wheels.append(art.find_child(part,true,false))
    var hidden = {}
    for m in model.find_children("*","MeshInstance3D",true,false):
        if m.layers: hidden[m] = m.layers
    if hidden.is_empty():
        art.free()
        return
    # Match the stock 6.8 m local length before the game's vehicle scale.
    art.scale = Vector3.ONE * (6.8 / 8.3334)
    model.add_child(art)
    var scale_factor = art.global_basis.y.length()
    for m in hidden: m.layers = 0
    rigs[v.get_instance_id()] = {"v":v,"art":art,"hidden":hidden,"pose":v.global_transform,
        "radius":.611938*scale_factor,"wheelbase":4.54*scale_factor,"wheels":wheels,"roll":0.0,"steer":0.0}

func _animate(r,dt):
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2: travel = 0
    var steer := clampf(atan(turn*r.wheelbase/travel),-.45,.45) if absf(travel)>.0001 else 0.0
    r.steer = move_toward(r.steer,steer,dt*3)
    r.roll = wrapf(r.roll-travel/r.radius,-PI,PI)
    for i in 4:
        r.wheels[i].rotation = Vector3(r.roll,r.steer if i<2 else 0.0,0.0)


func _remove(id):
    var r = rigs[id]
    rigs.erase(id)

    for m in r.hidden:
        if is_instance_valid(m): m.layers = r.hidden[m]
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

extends Node

var api
var template
var rigs := {}

func _attach(v):
    var model = v.get_node_or_null("Model")
    if not model: return
    # Depending on suspension, the hull sits directly under Model or under Sprung.
    var body = model.get_node_or_null("Sprung")
    if not body or not body.has_node("Hull"): body = model
    if not body.has_node("Hull") or not v._mg or not v._mg_barrel or not v._mg_muzzle: return
    var hidden := {}
    var meshes = model.find_children("*","MeshInstance3D",true,false)
    if v.get("_mark_plates") is Array: meshes.append_array(v._mark_plates)
    for m in meshes:
        if is_instance_valid(m) and m is MeshInstance3D and m.layers: hidden[m] = m.layers
    var art = template.duplicate()
    art.name = "BundeswehrDingo"
    # GLB forward is +X. Keep the imported root transform.
    art.rotate_y(PI/2)
    body.add_child(art)
    var tip := Marker3D.new()
    art.find_child("Canon_01_19",true,false).add_child(tip)
    tip.position.x = .366
    var r = {"v":v,"art":art,"hidden":hidden,"pose":v.global_transform,
        "turret":art.find_child("Tourelle_01_25",true,false),
        "gun":art.find_child("Axe_Canon_01_21",true,false),
        "rear":art.find_child("Roue_01_15",true,false),
        "front":[art.find_child("Roue_Droite_01_16",true,false),art.find_child("Roue_Gauche_01_17",true,false)],
        "roll":0.0,"steer":0.0,"tip":tip,"muzzle":v._mg_muzzle,"original":v._mg_muzzle.position}
    for m in hidden: m.layers = 0
    rigs[v.get_instance_id()] = r
    _animate(r,0.0)

func _animate(r,dt):
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2: travel = 0
    var steer := clampf(atan(turn*3.812/travel),-.55,.55) if absf(travel)>.0001 else 0.0
    r.steer = move_toward(r.steer,steer,dt*3)
    r.roll = wrapf(r.roll-travel/.599,-PI,PI)
    r.rear.rotation.z = r.roll
    for w in r.front: w.rotation = Vector3(0,r.steer,r.roll)
    # Native MaxxPro handles targeting, firing, ammunition and recoil.
    r.turret.rotation.y = r.v._mg.rotation.y
    r.gun.rotation.z = r.v._mg_barrel.rotation.x
    r.gun.position.x = -.001 - (r.v._mg_barrel.position.z-r.v._mg_barrel_rest_z)
    r.muzzle.global_position = r.tip.global_position

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    if is_instance_valid(r.muzzle): r.muzzle.position = r.original
    for m in r.hidden:
        if is_instance_valid(m): m.layers = r.hidden[m]
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

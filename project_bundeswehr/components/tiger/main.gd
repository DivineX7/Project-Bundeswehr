extends Node

const TITLE = "Tiger UHT"
var api
var game
var template
var rigs := {}

# Fleet only calls this for an Apache owned by a Bundeswehr side.
func _attach(v):
    var f = v.get("heli")
    if not v.is_inside_tree() or not is_instance_valid(f) or not is_instance_valid(f._rotor):
        return
    var stock = f._rotor.get_parent()
    var r = {"v":v,"f":f,"layers":{},"name":f.airframe_name}
    if not game.attach(r):
        return
    var art = template.duplicate()
    r.art = art
    r.main = art.get_node("MainRotor")
    r.tail = art.get_node("TailRotor")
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
    _launchers(r,stock)
    rigs[v.get_instance_id()] = r
    f.airframe_name = TITLE

func _place(r,node,point):
    r.launchers[node] = node.position
    node.global_position = point

func _launchers(r,stock):
    r.launchers = {}
    # Move the original markers so launch effects and projectiles share an origin.
    if r.f.get("_pods") is Array:
        for pod in r.f._pods:
            if not is_instance_valid(pod) or not pod is Node3D: continue
            var side = "PodL" if r.art.to_local(pod.global_position).x < 0 else "PodR"
            _place(r,pod,r.art.get_node(side+"/Exit").global_position)
    # Stock stations alternate left/right, then inner/outer, then upper/lower.
    for i in 8:
        var rail = stock.find_child("Hellfire"+str(i),true,false)
        if not rail is Node3D: continue
        var x = 1.27 if i%4 < 2 else 1.56
        var y = 1.42 if i < 4 else 1.13
        # Defilade spawns the missile nose 0.99 model units ahead of the rail.
        _place(r,rail,r.art.to_global(Vector3(-x if i%2==0 else x,y,-1.19+.99)))

func _animate(r,_dt):
    if is_instance_valid(r.f._rotor): r.main.rotation.y = r.f._rotor.rotation.y
    if is_instance_valid(r.f._tail): r.tail.rotation.x = r.f._tail.rotation.x

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    game.detach(r)
    for node in r.launchers:
        if is_instance_valid(node): node.position = r.launchers[node]
    if is_instance_valid(r.art): r.art.free()
    for mesh in r.layers:
        if is_instance_valid(mesh) and mesh.layers == 0: mesh.layers = r.layers[mesh]
    if is_instance_valid(r.f) and r.f.airframe_name == TITLE: r.f.airframe_name = r.name

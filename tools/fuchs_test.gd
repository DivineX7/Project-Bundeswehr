extends SceneTree
const APC = preload("res://vehicle_stub.gd")
class Truck extends Node3D:
    var kind = 6
    var team = 1
    var crates = 12
var mod_dir
func log_info(s): print(s)
func log_warn(s): print(s)
func load_gltf(path):
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    assert(doc.append_from_file(mod_dir.path_join(path),state)==OK)
    return doc.generate_scene(state)
func _initialize(): call_deferred("run")
func run():
    mod_dir = OS.get_cmdline_user_args()[0]
    var src = GDScript.new()
    src.source_code = FileAccess.get_file_as_string(mod_dir.path_join("main.gd"))
    assert(src.reload()==OK)
    var mod = src.new()
    root.add_child(mod)
    mod.api = self
    mod.template = load_gltf("Fuchs.glb")
    var truck = Truck.new()
    root.add_child(truck)
    var model = Node3D.new()
    model.name = "Model"
    truck.add_child(model)
    var cab = MeshInstance3D.new()
    cab.mesh = BoxMesh.new()
    model.add_child(cab)
    mod._attach(truck)
    var rig = mod.rigs[truck.get_instance_id()]
    truck.position.z -= 1
    mod._animate(rig,.2)
    assert(cab.layers==0 and rig.parts.Roll6.rotation.x<0 and truck.crates==12)
    mod._remove(truck.get_instance_id())
    assert(cab.layers==1)
    truck.free()
    var v = APC.new()
    root.add_child(v)
    var parent = v
    for part in ["Model","Sprung"]:
        var n = Node3D.new()
        n.name = part
        parent.add_child(n)
        parent = n
    var hull := MeshInstance3D.new()
    hull.name = "Hull"
    hull.mesh = BoxMesh.new()
    v.get_node("Model/Sprung").add_child(hull)
    var ramp = Node3D.new()
    ramp.name = "Ramp"
    parent.add_child(ramp)
    assert(mod._apc(v))
    v.kind = 9
    assert(not mod._apc(v))
    v.kind = 1
    var utility = v.utility
    mod._attach(v)
    assert(mod.rigs.size()==1 and hull.layers==0)
    assert(v.get_script()==APC and is_same(utility,v.utility))
    assert(v.gun_range()==105.0 and v.weapon_range()==0.0 and not v.has_duel_weapon())
    assert(v.crates==7 and v.bay==v)
    var r = mod.rigs.values()[0]
    mod._animate(r,.1)
    assert(r.open==0)
    ramp.rotation.x = 0.7
    mod._animate(r,.5)
    assert(r.open>0.7)
    ramp.rotation.x = 0
    mod._animate(r,2.0)
    assert(r.open==0)
    utility.bearer = v
    mod._animate(r,.5)
    assert(r.open>0.7)
    utility.bearer = null
    utility.wounded.append(1)
    mod._animate(r,.5)
    assert(r.open==1)
    mod._animate(r,3.0)
    assert(r.open==0)
    utility.wounded.clear()
    mod._animate(r,.5)
    assert(r.open>0.7)
    mod._animate(r,3.0)
    utility.coming.append(2)
    mod._animate(r,.5)
    assert(r.open>0.7)
    utility.coming.clear()
    utility.prisoners.append(2)
    mod._animate(r,.5)
    assert(r.open==1)
    mod._animate(r,3.0)
    assert(r.open==0)
    utility.prisoners.clear()
    mod._animate(r,.5)
    assert(r.open>0.7)
    mod._animate(r,3.0)
    assert(r.open==0)
    v.passengers = 1
    mod._animate(r,.5)
    assert(r.parts.DoorL.rotation.y < -1 and r.parts.DoorR.rotation.y>1)
    v.position.z -= 1
    v.rotation.y = .1
    mod._animate(r,.2)
    assert(r.hold==0 and r.open<0.8)
    assert(r.parts.Axle1.rotation.y>0 and r.parts.Roll6.rotation.x<0)
    assert(not r.parts.has("MG3") and not r.parts.has("Ring") and not r.parts.has("Tip"))
    mod._remove(v.get_instance_id())
    assert(hull.layers==1 and parent.position.is_zero_approx())
    var flat = v.get_node("Model")
    hull.reparent(flat)
    ramp.reparent(flat)
    parent.free()
    mod._attach(v)
    var direct = mod.rigs[v.get_instance_id()]
    assert(not direct.ammo and direct.art.get_parent()==flat and direct.ramp==ramp)
    assert(hull.layers==0)
    mod._remove(v.get_instance_id())
    assert(hull.layers==1)
    hull.name = "Other"
    mod._attach(v)
    assert(mod.rigs.is_empty() and hull.layers==1)
    mod.template.free()
    assert(v.get_script()==APC and v.passengers==1 and v.crates==7)
    assert(is_same(v.utility,utility) and v.utility.wounded.is_empty() and v.utility.prisoners.is_empty())
    mod.free()
    v.free()
    print("FUCHS_OK")
    quit()

extends SceneTree
const APC = preload("res://vehicle_stub.gd")
class Card extends Control:
    var vm = {"name":"Utility Vehicle","arms":[{"word":"HEAVY MG"},{"word":"CRATES","n":7},{"word":"CABIN","say":"0 / 14"}]}
    var _hulls := []
    var _hull_card = self
    var _dossier = self
    func show_hull(data): vm=data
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
    mod._mod_init(self)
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
    var card = Card.new()
    root.add_child(card)
    card._hulls = [v]
    mod._hud(card)
    assert(card.vm.name=="TPz Fuchs" and card.vm.arms[0].n==7 and card.vm.arms[1].say=="0 / 14")
    mod._mod_unload()
    assert(hull.layers==1 and parent.position.is_zero_approx() and card.vm.name=="Utility Vehicle" and card.vm.arms.size()==3)
    assert(v.get_script()==APC and v.passengers==1 and v.crates==7)
    assert(is_same(v.utility,utility) and v.utility.wounded.is_empty() and v.utility.prisoners.is_empty())
    mod.free()
    v.free()
    card.free()
    print("FUCHS_OK")
    quit()

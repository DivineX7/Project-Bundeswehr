extends SceneTree
const APC = preload("res://vehicle_stub.gd")
class Truck extends Node3D:
    var kind = 6
    var team = 1
    var crates = 12
class Tile extends Control:
    var tool = 22
    var texture
    var label = "AMMO TRUCK"
    var _image = TextureRect.new()
    var card
    var tex
    var _pic = self
class Marks extends Node:
    var _baked_for := 1.0
    var _unit_marks = self
class Card extends Control:
    var vm = {"name":"Utility Vehicle","arms":[{"word":"HEAVY MG"},{"word":"CRATES","n":7},{"word":"CABIN","say":"0 / 14"}]}
    var _hulls := []
    var _hull_card = self
    var _dossier = self
    func show_hull(data): vm=data
var mod_dir
func load_script(file):
    var script = GDScript.new()
    var source = FileAccess.get_file_as_string(mod_dir.path_join(file))
    script.source_code = source.replace("extends RefCounted", """extends RefCounted
class Vehicle:
    enum Kind {APC=1, AMMO=6}
class Game:
    static func faction_of(team): return team
class CommandLayer:
    enum Tool {AMMO_TRUCK=22}
class Faction:
    enum Kind {BLUE=0}
class UnitFigures:
    static var _tex := {"0|apc|1":ImageTexture.new(),"1|apc|1":"east","0|bradley|9":"marder"}
    static func texture(_side,_role,_kind): pass
""")
    assert(script.reload()==OK)
    return script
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
    mod.set_process(false)
    assert(mod.icon.get_size()==Vector2(800,480))
    assert(mod.portrait.get_size()==Vector2(600,360))
    assert(mod.ammo_icon != mod.icon and mod.ammo_icon.get_size()==Vector2(800,480))
    assert(mod.ammo_portrait != mod.portrait and mod.ammo_portrait.get_size()==Vector2(600,360))
    var marks = Marks.new()
    root.add_child(marks)
    var cache = mod.figures.cache()
    var stock = cache["0|apc|1"]
    var stock_truck = ImageTexture.new()
    cache["0|ammo|6"] = stock_truck
    cache["1|ammo|6"] = "east"
    mod._sync_marks(marks)
    assert(cache["0|apc|1"]==mod.mark and marks._baked_for==0.0)
    assert(cache["1|apc|1"]=="east" and cache["0|bradley|9"]=="marder")
    marks._baked_for = 1.0
    mod._sync_marks(marks)
    assert(marks._baked_for==1.0)
    assert(cache["0|ammo|6"]==mod.mark and cache["1|ammo|6"]=="east")
    var truck = Truck.new()
    root.add_child(truck)
    assert(not mod._eligible(truck))
    truck.team = 0
    assert(mod._eligible(truck))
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
    var dossier = Card.new()
    root.add_child(dossier)
    dossier._hulls = [truck]
    dossier.vm.name = "Ammo Truck"
    mod._hud(dossier)
    assert(dossier.vm.photo==mod.ammo_portrait and dossier.vm.name=="Ammo Truck" and dossier.vm.arms.size()==3)
    mod._clear_card()
    dossier.free()
    mod._remove(truck.get_instance_id())
    assert(cab.layers==1)
    truck.free()
    var tile = Tile.new()
    root.add_child(tile)
    tile.add_child(tile._image)
    tile.tooltip_text = "Supply"
    mod._patch([tile],{},false)
    assert(tile.texture==null)
    mod._patch([tile],{})
    assert(tile.texture==mod.ammo_icon and tile.label=="AMMO TRUCK" and tile.tooltip_text=="Supply")
    tile._image.texture = null
    var stock_icon = ImageTexture.new()
    var sidebar = {22:stock_icon}
    mod._rts_cache = sidebar
    mod._sync_rts_icons()
    assert(sidebar[22]==mod.ammo_icon)
    mod._bind_rts_cache(null)
    assert(sidebar[22]==stock_icon)
    assert(tile._image.texture==mod.ammo_icon)
    mod._release({})
    assert(tile.texture==null and tile._image.texture==null)
    tile.card = {"name":"Ammo Truck","tool":22,"vehicle":true}
    mod._patch([tile],{})
    assert(tile.tex==mod.ammo_icon and tile.card.name=="Ammo Truck")
    mod._release({})
    assert(tile.tex==null)
    tile.free()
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
    assert(card.vm.photo==mod.portrait)
    assert(card.vm.name=="TPz Fuchs" and card.vm.arms[0].n==7 and card.vm.arms[1].say=="0 / 14")
    mod._mod_unload()
    assert(cache["0|ammo|6"]==stock_truck)
    assert(cache["0|apc|1"]==stock and marks._baked_for==0.0)
    marks.free()
    assert(hull.layers==1 and parent.position.is_zero_approx() and card.vm.name=="Utility Vehicle" and card.vm.arms.size()==3)
    assert(v.get_script()==APC and v.passengers==1 and v.crates==7)
    assert(is_same(v.utility,utility) and v.utility.wounded.is_empty() and v.utility.prisoners.is_empty())
    mod.free()
    v.free()
    card.free()
    print("FUCHS_OK")
    quit()

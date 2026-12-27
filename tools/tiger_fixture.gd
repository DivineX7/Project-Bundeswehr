extends RefCounted

# Exercise the faction component with the real fleet dispatch, script swap and GLB.
const STUBS = """
class Vehicle extends Node3D:
    enum Kind { AMMO, LEOPARD, SAM, EXCAVATOR, APC, STRYKER, MAXXPRO, TRUCK, ARTILLERY, APACHE, BLACKHAWK, GRAD }
    var kind = Kind.APACHE
    var team = 0
    var dead = false
    var net_puppet = false
    var hp = 200.0
    var heli
    func max_hp() -> float: return 200.0

class Helicopter extends Node3D:
    var veh
    var airframe_name = "AH-64"
    var hover_yaw_rate = 2.0
    var yaw_rate = 1.0
    var top_speed = 15.0
    var _vel = Vector3.ZERO
    var _rotor
    var _tail
    var _pods = []
    var hellfires = 8
    var rockets = 38
    var shots = 0
    func _tick_cannon(_delta: float) -> void: shots += 1
    func tick(delta: float) -> void:
        _tick_cannon(delta)
        if hellfires > 0: hellfires -= 1
        if rockets > 0: rockets -= 1
        _vel = Vector3(minf(top_speed,_vel.x + 10 * delta),2,0)

class CommandLayer:
    enum Tool { AMMO_TRUCK, LEOPARD, SAM, EXCAVATOR, APC, STRYKER, MAXXPRO, TRUCK, ARTILLERY, HIND, BLACKHAWK, GRAD, AIRSTRIKE, SU35, MINE_DROP, NAPALM }
"""

class TestPanel extends Node:
    var _dossier = self
    var _hulls = []
    var _hull_card = self
    var vm = {}
    func show_hull(view): vm = view

func _compile(source):
    var code = GDScript.new()
    code.source_code = source + "\n" + STUBS
    if code.reload() != OK: return null
    return code

func _apache(root,code):
    var v = code.Vehicle.new()
    root.add_child(v)
    var f = code.Helicopter.new()
    v.add_child(f)
    v.heli = f
    f.veh = v
    f._rotor = Node3D.new()
    f._tail = Node3D.new()
    f.add_child(f._rotor)
    f.add_child(f._tail)
    var rail = Marker3D.new()
    rail.name = "Hellfire0"
    f.add_child(rail)
    for side in [-1,1]:
        var pod = Marker3D.new()
        f.add_child(pod)
        pod.position.x = side
        f._pods.append(pod)
    return v

func check(root,folder):
    var tiger = folder.path_join("components/tiger")
    var code = _compile(FileAccess.get_file_as_string(tiger.path_join("game.gd")))
    var cards_code = _compile(FileAccess.get_file_as_string(folder.path_join("fleet_cards.gd")))
    if not code or not cards_code: return false
    var adapter = code.new()
    var shared = FileAccess.get_file_as_string(folder.path_join("marder.gd"))
    var fleet = FileAccess.get_file_as_string(folder.path_join("fleet.gd"))
    var harness = GDScript.new()
    harness.source_code = """
extends RefCounted
var Vehicle
var V
var session = self
var parts = {}
var models = {}
var PAINTED = []
var leopard_audio
var digger
var mounts
func owns(side): return side == 0
""" + shared.substr(shared.find("func swap(")).get_slice("func attach(",0) + fleet.substr(fleet.find("func fit(v):")).get_slice("func physics(",0)
    if harness.reload() != OK: return false
    var dispatch = harness.new()
    dispatch.Vehicle = code.Vehicle
    dispatch.V = code.Vehicle.Kind
    adapter.data = dispatch
    var mod = load(tiger.path_join("main.gd")).new()
    mod.game = adapter
    dispatch.parts[dispatch.V.APACHE] = mod
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    if doc.append_from_file(tiger.path_join("Tiger.glb"),state) != OK: return false
    mod.template = load(tiger.path_join("model.gd")).new().build(doc.generate_scene(state))
    var v = _apache(root,code)
    var west = _apache(root,code)
    west.team = 1
    dispatch.fit(west)
    west.heli.tick(1.0)
    assert(west.heli.shots == 1 and west.max_hp() == 200 and west.heli._vel.x == 10)
    assert(mod.rigs.is_empty())
    # Host metadata and replicated names must each protect the original hull.
    var bosch = _apache(root,code)
    for tag in [&"ah1z_train",&"ah1z_gunship",&"ah6_train",&"ah6_gunship",&"apache_gunship"]:
        bosch.set_meta(tag,true)
        dispatch.fit(bosch)
        assert(mod.rigs.is_empty() and bosch.max_hp()==200)
        bosch.remove_meta(tag)
    for label in ["BLUE_AH1ZGunship1","Apache_AH1ZTrain","BLUE_LittleAH6Gunship1","Apache_LittleAH6Train","BLUE_ApacheGunship1"]:
        bosch.name = label
        dispatch.fit(bosch)
        assert(mod.rigs.is_empty() and bosch.heli.get_script()==code.Helicopter)
    bosch.kind = dispatch.V.BLACKHAWK
    bosch.name = "BlackHawk_LittleMH6Train"
    assert(dispatch._bosch_heli(bosch))
    bosch.name = "BlackHawk"
    assert(not dispatch._bosch_heli(bosch))
    bosch.set_meta(&"mh6_train",true)
    assert(dispatch._bosch_heli(bosch))
    bosch.free()
    # A late identity must invalidate an existing Tiger without renaming the Viper.
    var late = _apache(root,code)
    late.name = "BLUE_Apache1"
    dispatch.fit(late)
    var late_id = late.get_instance_id()
    assert(dispatch._valid(mod.rigs[late_id],late.kind))
    late.set_meta(&"ah1z_train",true)
    late.heli.airframe_name = "AH-1Z"
    assert(not dispatch._valid(mod.rigs[late_id],late.kind))
    mod._remove(late_id)
    dispatch.models.erase(late_id)
    dispatch.fit(late)
    assert(mod.rigs.is_empty() and late.hp==200 and late.max_hp()==200 and late.heli.airframe_name=="AH-1Z")
    late.free()
    v.hp = 150.0
    dispatch.fit(v)
    dispatch.fit(v)
    var id = v.get_instance_id()
    var r = mod.rigs[id]
    var f = v.heli
    assert(not r.art.has_node("Chin") and not r.art.find_child("MG",true,false))
    assert(r.art.find_child("Pars_22",true,false).is_visible_in_tree())
    assert(not r.art.find_child("Mistral_21",true,false))
    for pod in ["PodL","PodR"]:
        assert(r.art.get_node(pod).get_child(-1).multimesh.instance_count == 19)
    assert(f._pods[0].position.x < -1 and f.get_node("Hellfire0").position != Vector3.ZERO)
    assert(v.max_hp() == 180.0 and v.hp == 135.0)
    assert(f.hover_yaw_rate == 2.3 and f.yaw_rate == 1.15)
    f.tick(1.0)
    assert(f._vel.is_equal_approx(Vector3(11,2,0)))
    assert(f.shots == 0 and f.hellfires == 7 and f.rockets == 37)
    f.tick(.39)
    assert(is_equal_approx(f._vel.x,15.0) and f.top_speed == 15.0)
    f._rotor.rotation.y = .8
    mod._animate(r,.01)
    assert(is_equal_approx(r.main.rotation.y,.8))
    var panel = TestPanel.new()
    panel._hulls = [v]
    var native = {"name":"AH-64","arms":[{"word":"30 MM CANNON"},{"word":"HELLFIRE","n":6},{"word":"ROCKETS","n":36}]}
    panel.vm = native
    var cards = cards_code.new()
    cards.setup(null)
    cards.textures["tiger/Tiger.png"] = ImageTexture.new()
    cards.selection(panel,dispatch.models)
    assert(panel.vm.name == "Tiger UHT" and panel.vm.arms == native.arms.slice(1))
    cards.clear()
    assert(panel.vm == native and native.arms.size() == 3)
    panel.free()
    for i in 40: f.tick(.1)
    assert(f.shots == 0 and f.hellfires == 0 and f.rockets == 0)
    f.hellfires = 8
    f.rockets = 38
    f.tick(.1)
    assert(f.shots == 0 and f.hellfires == 7 and f.rockets == 37)
    mod._remove(id)
    assert(v.hp == 150 and v.max_hp() == 200 and f.airframe_name == "AH-64")
    assert(f.hover_yaw_rate == 2 and f.yaw_rate == 1 and f.rockets == 37 and f.hellfires == 7)
    assert(f._pods[0].position.x == -1 and f.get_node("Hellfire0").position == Vector3.ZERO)
    f.tick(.1)
    assert(f.shots == 1)
    v.net_puppet = true
    v.hp = 104.0
    mod._attach(v)
    assert(v.hp == 104 and v.max_hp() == 180)
    mod._remove(id)
    assert(v.hp == 104 and v.max_hp() == 200)
    v.free()
    west.free()
    mod.template.free()
    mod.free()
    return true

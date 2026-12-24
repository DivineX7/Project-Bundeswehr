extends SceneTree

class Flight extends Node:
    var _pods = []
    var _rotor = Node3D.new()
    var _tail = Node3D.new()
    var _muzzle = Node3D.new()
    var _vel = Vector3.ZERO
    var mast_y = 3.8
    var top_speed = 80.0
    var hover_yaw_rate = 2.0
    var airframe_name = "Apache"
    var cannon_rate = .08
    var cannon_sfx = 20
    var rockets_max = 76
    var rockets = 76
    var hellfires_max = 16
    var hellfires = 16
    var cannon_max = 1200
    var cannon = 1200

class Hull extends Node3D:
    var heli = Flight.new()
    var kind = 12
    var dead = false
    var hp = 100.0
    var _mg_cls
    var _mg_rounds = 0
    var fired = 0
    func _shoot_mg_at(origin,at,smoke,reach,sound=-1):
        assert(sound==81)
        assert(_mg_cls.damage==42 and is_equal_approx(origin.distance_to(at),reach))
        fired += 1
        return true
    func max_hp(): return 100.0

class Shot extends Node3D:
    var live = true
    var net_cosmetic = false
    var shooter
    var _dir = Vector3.RIGHT

class PurchaseTile extends Control:
    var card = {"name":"AH-64 GUNSHIP","tool":77}
    var tex = ImageTexture.new()
    var _pic = self

class TigerPanel extends Control:
    var _unit_marks = self
    var _baked_for = 1.0
    var command = self
    var sandbox = self
    var _tray = self
    var _faction = 0
    var _cards = [self]
    var label = "APACHE"
    var texture
    var tool = 1
    var _dossier = self
    var _hulls = []
    var _hull_card = self
    var vm = {"name":"Apache","arms":[{"word":"CANNON"},{"word":"HELLFIRE"}]}
    func show_hull(data): vm = data

class Bridge:
    var original = ImageTexture.new()
    var cache = {"0|apache|12":original,"1|apache|12":"other","0|blackhawk|13":"transport"}
    func figures(): return cache
    func figure_key(): return "0|apache|12"
    func hmg_sound(): return 81
    var prices = [55,1000]
    func apache(): return 12
    func tool(): return 1
    func costs(): return prices
    func cannon(n): return n is Shot
    func heavy(): return {"damage":0,"fire_interval":0,"mag_size":0,"sight_range":250.0}

var mod_dir
var online = false
var units = []
var panel = TigerPanel.new()
func log_info(s): print(s)
func log_warn(s): push_error(s)
func get_game(): return panel
func is_in_match(): return true
func is_online_mp(): return online
func get_vehicles(): return units
func load_script(path):
    if path=="game.gd": return Bridge
    var code = GDScript.new()
    code.source_code = FileAccess.get_file_as_string(mod_dir.path_join(path))
    assert(code.reload()==OK)
    return code
func load_gltf(path):
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    assert(doc.append_from_file(mod_dir.path_join(path),state)==OK)
    return doc.generate_scene(state)
func _initialize(): call_deferred("run")

# Compile the actual bridge with stand-ins for the game's global classes.
func check_bridge():
    var code = GDScript.new()
    code.source_code = FileAccess.get_file_as_string(mod_dir.path_join("game.gd")) + """
class UnitFigures:
    static var _tex = {}
    static func texture(faction,figure,kind):
        var key = "%d|%s|%d" % [faction,figure,kind]
        if not _tex.has(key): _tex[key] = ImageTexture.new()
        return _tex[key]
class Faction:
    enum Kind { BLUE }
class Vehicle extends Node:
    enum Kind { APACHE=15, MAXXPRO=22 }
    var kind
    func _mg_setup(): pass
    func _make_mg_class(): return {}
class CommandLayer:
    const TOOL_UNIT = [15]
class RtsSettings:
    static func i(): return {"tool_cost":[1000]}
class CannonShell extends Node:
    pass
class Game:
    enum Sfx { HULL_HMG }
"""
    if code.reload()!=OK: return false
    var bridge = code.new()
    var figures = bridge.figures()
    assert(bridge.figure_key()=="0|apache|15" and figures.has(bridge.figure_key()))
    assert(is_same(figures,bridge.figures()))
    print("TIGER BRIDGE OK")
    return true

func run():
    mod_dir = OS.get_cmdline_user_args()[0]
    var faction = load("res://tiger_fraktion.gd")
    if not faction.can_instantiate() or not faction.new().check(root,mod_dir.get_base_dir().path_join("bw_fraktion")):
        quit(1)
        return
    if not check_bridge():
        quit(1)
        return
    var mod = load_script("main.gd").new()
    root.add_child(mod)
    mod._mod_init(self)
    var cache = mod.game.cache
    mod.set_process(false)
    var v = Hull.new()
    var f = v.heli
    root.add_child(v)
    v.add_child(f)
    for n in [f._rotor,f._tail,f._muzzle]: v.add_child(n)
    v.rotation = Vector3(.1,.8,-.2)
    var original = {}
    for i in 10:
        var marker = Node3D.new()
        marker.name = "Hellfire"+str(i) if i<8 else ("PodL" if i==8 else "PodR")
        marker.position = Vector3(-2 if i%2==0 else 2,.8,-4)
        v.add_child(marker)
        original[marker] = marker.position
        if i>=8: f._pods.append(marker)
    var mesh = MeshInstance3D.new()
    v.add_child(mesh)
    var other = Hull.new()
    other.kind = 11
    root.add_child(other)
    other.add_child(other.heli)
    for n in [other.heli._rotor,other.heli._tail,other.heli._muzzle]: other.add_child(n)
    units = [v,other]
    root.add_child(panel)
    var buy = PurchaseTile.new()
    var transport = PurchaseTile.new()
    transport.card = {"name":"UH-60","tool":78}
    panel.add_child(buy)
    panel.add_child(transport)
    panel._cards.append_array([buy,transport])
    var original_card = buy.card
    var original_tex = buy.tex
    panel._hulls = [v]
    mod._process(.2)
    assert(panel.label=="TIGER UHT" and panel.vm.name=="Tiger UHT")
    assert(mod.mark is ImageTexture and mod.mark!=mod.icon and cache["0|apache|12"]==mod.mark)
    assert(cache["1|apache|12"]=="other" and cache["0|blackhawk|13"]=="transport")
    assert(panel._baked_for==0.0)
    panel._baked_for = 1.0
    assert(buy.card.name=="TIGER UHT" and buy.tex==mod.icon and buy.card.tool==77)
    assert(original_card.name=="AH-64 GUNSHIP" and transport.card.name=="UH-60")
    panel._faction = 1
    mod._process(.2)
    assert(is_same(buy.card,original_card) and buy.tex==original_tex)
    panel._faction = 0
    mod._process(.2)
    assert(buy.card.name=="TIGER UHT")
    assert(panel.vm.arms[1].word=="PARS 3 LR" and panel.vm.arms[0].word=="12,7 MM MG")
    assert(mod.icon is Texture2D and panel.vm.photo==mod.portrait and panel.texture==mod.icon)
    assert(mod.portrait.get_width()==176)
    assert(f.cannon_sfx==81 and other.heli.cannon_sfx==20)
    for i in range(8):
        panel.vm = {"name":"AH-64","arms":[{"word":"HELLFIRE","n":8-i}]}
        mod._process(.01)
        assert(panel.vm.name=="Tiger UHT" and panel.vm.photo==mod.portrait)
        assert(panel.vm.arms[0].word=="PARS 3 LR" and panel.vm.arms[0].n==8-i)
    panel._hulls = [other]
    panel.vm = {"name":"Fuchs"}
    mod._process(.01)
    assert(panel.vm=={"name":"Fuchs"})
    panel._hulls = [v]
    panel.vm = {"name":"Apache","arms":[{"word":"CANNON"},{"word":"HELLFIRE"}]}
    mod._process(.01)
    assert(mod.rigs.size()==1 and mesh.layers==0 and mod.game.prices==[55,850])
    var r = mod.rigs[v.get_instance_id()]
    assert(r.launchers.size()==10)
    for pod in f._pods:
        var exit = r.art.get_node(str(pod.name)+"/Exit")
        assert(pod.global_position.is_equal_approx(exit.global_position))
    for i in 8:
        var launch = r.art.to_local(v.get_node("Hellfire"+str(i)).global_position)+Vector3.FORWARD*.99
        assert(absf(launch.z+1.19)<.001)
        assert(absf(launch.y-(1.42 if i<4 else 1.13))<.001)
        assert(absf(launch.x-(-1 if i%2==0 else 1)*(1.27 if i%4<2 else 1.56))<.001)
    v.rotation = Vector3.ZERO
    assert(is_equal_approx(v.hp,90))
    var body = r.art.find_child("Object_4",true,false)
    var origin = r.art.to_local(r.gun.global_position)
    var faces = body.mesh.get_faces()
    var start = body.to_local(r.art.to_global(origin))
    var end = body.to_local(r.art.to_global(origin+Vector3.UP))
    var gap = INF
    for i in range(0,faces.size(),3):
        var hit = Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])
        if hit!=null:
            gap = minf(gap,r.art.to_local(body.to_global(hit)).y-origin.y)
    print("Chin mount clearance: ",gap)
    assert(gap>.16 and gap<.34)
    assert(r.art.find_child("Pars_22",true,false).is_visible_in_tree())
    assert(not r.art.find_child("Mistral_21",true,false).is_visible_in_tree())
    for pod in ["PodL","PodR"]:
        assert(r.art.get_node(pod).get_child(-1).multimesh.instance_count==19)
    assert(f.rockets==38 and f.hellfires==8 and f.cannon==800)
    assert(f.hover_yaw_rate>2 and f.cannon_rate==.12)
    f._rotor.rotation.y = .8
    f._tail.rotation.x = .5
    f._muzzle.rotation.y = .7
    f._vel = Vector3(10,1,0)
    f.rockets -= 3
    f.hellfires -= 1
    mod._process(.2)
    assert(is_equal_approx(r.main.rotation.y,.8) and is_equal_approx(r.tail.rotation.x,.5))
    assert(is_equal_approx(r.gun.global_rotation.y,.7))
    assert(is_equal_approx(f._vel.x,11) and f._vel.y==1)
    for who in [v,other]:
        var shot = Shot.new()
        shot.shooter = who
        root.add_child(shot)
        await process_frame
        if who==other:
            assert(shot.live)
            shot.free()
    assert(v.fired==1 and other.fired==0 and v._mg_cls==null)
    online = true
    assert(panel._baked_for==1.0)
    mod._process(.01)
    assert(panel._baked_for==0.0)
    assert(cache["0|apache|12"]==mod.game.original)
    assert(mod.rigs.is_empty() and mesh.layers==1 and mod.game.prices[1]==1000)
    for marker in original: assert(marker.position==original[marker])
    assert(is_equal_approx(v.hp,100))
    assert(panel.label=="APACHE" and panel.vm.name=="Apache" and panel.vm.arms[1].word=="HELLFIRE")
    assert(f.cannon_sfx==20 and panel.texture==null and not panel.vm.has("photo"))
    assert(f.hellfires==15 and f.rockets==73 and f.cannon==1200 and f.airframe_name=="Apache")
    online = false
    mod._process(.2)
    assert(f.hellfires==7 and f.rockets==35)
    mod._mod_unload()
    assert(cache["0|apache|12"]==mod.game.original)
    assert(is_same(buy.card,original_card) and buy.tex==original_tex and buy.tooltip_text=="")
    assert(mesh.layers==1 and f.hover_yaw_rate==2)
    print("TIGER TEST OK")
    quit()

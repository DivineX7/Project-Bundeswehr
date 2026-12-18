extends SceneTree

var specs := {}
func register_setting(key,spec): specs[key] = spec
func get_setting(_key,fallback): return fallback

const TYPES = """
class MenuMusic:
    static func sfx_bus(): return &"SFX"
class CommandLayer:
    enum Tool {BRADLEY}
class RtsSettings:
    static var tool_cost := [421.0]
    static func i(): return RtsSettings
class Soldier extends Node3D:
    pass
class CannonShell extends Node:
    var armour := 100.0
    var harm_k := 1.0
    func _burst(at: Vector3, normal: Vector3, body: Object = null) -> void: pass
class Rocket extends CannonShell:
    var tow := true
class Vehicle extends Node3D:
    const RICOCHET_BLEED = 0.1
    var _tow_t := 0.0
    var tows_fired := 0
    var hull_ammo
    var kind := 0
    static func mg_class(_x): return RefCounted.new()
    static func ifv_gun_reach() -> float: return 100.0
    static func tow_reach() -> float: return 200.0
    func _tow_ready(): return true
    func _ifv_hull_ok(v,sight,reach,minimum): return true
    func _ifv_pick_hull(sight,reach,minimum): return null
    func _mg_man_in_envelope(who): return true
    func _fire_tow(_at):
        tows_fired += 1
        _tow_t = 45.0
    func is_ifv(): return true
    func is_tank(): return false
"""
class Ammo:
    var stow := 270
    var stow_max := 270
    var tows := 4
    var tows_max := 4
    func belt_size(_kind): return 30
class Card extends Button:
    var label := "Bradley"
    var tool := 0
    var texture: Texture2D
    var _image := TextureRect.new()
    var vm := {"name":"Bradley","arms":[{"arm":1},{"arm":2}]}
    func show_hull(data): vm=data
class Game extends Control:
    var command = self
    var _rts_sidebar = self
    var _grid = self
    var selected_vehicles := []
    var _dossier = self
    var _hulls := []
    var _hull_card

func _initialize(): call_deferred("run")
func run():
    var folder := OS.get_cmdline_user_args()[0]
    var src := FileAccess.get_file_as_string(folder.path_join("balance.gd"))
    var stub = load("res://koax_test.gd").STUB
    var script := GDScript.new()
    script.source_code = src.replace("extends RefCounted","extends RefCounted\n"+TYPES+stub.substr(stub.find("class Target")).indent("    ")+"\n")
    assert(script.reload()==OK)
    var b = script.new()
    b.register_options(self)
    assert(specs.size()==11)
    b.pricing(true)
    assert(script.RtsSettings.tool_cost[0]==358)
    specs.price.callback.call(100)
    b.pricing(true)
    assert(script.RtsSettings.tool_cost[0]==421)
    b.pricing(false)
    var g := Game.new()
    root.add_child(g)
    var v = script.Marder.new()
    g.add_child(v)
    v.add_child(v._mg)
    v.add_child(v._mg_muzzle)
    var a := Ammo.new()
    v.hull_ammo = a
    v.bw_belt = 200
    v.bw_spare = 800
    v.bw_config = b.options
    var r := {"source":v,"tuned":true}
    b.tune_store(r)
    assert(a.stow==390 and a.tows==3)
    a.stow -= 90
    a.tows -= 2
    specs.rounds.callback.call(30)
    specs.missiles.callback.call(0)
    b.tune_store(r)
    b.tune_store(r)
    assert(a.stow==0 and a.tows==0)
    specs.rounds.callback.call(420)
    specs.missiles.callback.call(3)
    b.tune_store(r)
    assert(a.stow==300 and a.tows==1)
    specs.gun_range.callback.call(80)
    assert(is_equal_approx(v.weapon_range(),80.0))
    v._fire_tow(Vector3.ZERO)
    assert(v._tow_t==56.25)
    var round20 = script.CannonShell.new()
    var missile = script.Rocket.new()
    specs.hard.callback.call(60)
    b.fit_round(round20)
    b.fit_round(missile)
    assert(is_equal_approx(round20.armour,60.0) and is_equal_approx(round20.harm_k,0.85))
    assert(is_equal_approx(missile.armour,85.0))
    round20.free()
    missile.free()
    specs.rate.callback.call(200)
    specs.reload.callback.call(75)
    v._mg_reload = 8.0
    v._ifv_fire(Vector3.ZERO)
    assert(is_equal_approx(v._mg_cd,0.13) and is_equal_approx(v._mg_reload,6.0))
    var ui := GDScript.new()
    ui.source_code = FileAccess.get_file_as_string(folder.path_join("display.gd"))
    assert(ui.reload()==OK)
    var u = ui.new()
    u.setup(folder,b.tool_id())
    u.bind_game(g)
    var c := Card.new()
    g.add_child(c)
    c.add_child(c._image)
    g._hull_card = c
    g._hulls = [v]
    g.selected_vehicles = [v]
    var rigs = {v.get_instance_id():r}
    u.refresh(rigs)
    assert(c.label=="MARDER 1A3" and c.texture!=null and c.vm.name=="Marder 1A3")
    assert(c.vm.arms.size()==3 and c.vm.arms[2].word=="MILAN  1/3")
    v.bw_belt -= 1
    u.refresh(rigs)
    assert(c.vm.arms[1].word=="MG3  199 + 800")
    c.hide()
    u.refresh(rigs)
    assert(u.overlay.visible)
    g.selected_vehicles.clear()
    u.refresh(rigs)
    assert(not u.overlay.visible)
    u.restore()
    assert(c.label=="Bradley" and c.texture==null and c.vm.name=="Bradley")
    g.free()
    print("MARDER_UI_BALANCE_OK")
    quit()

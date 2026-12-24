extends SceneTree

const TYPES = """
class Game:
    static func faction_of(team): return team
class Faction:
    enum Kind {BLUE}
class UnitFigures:
    static var _tex := {}
    static func texture(team,category,kind):
        var key = "%d|%s|%d" % [team,category,kind]
        if not _tex.has(key):
            _tex[key] = ImageTexture.new()
        return _tex[key]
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
    enum Kind {BRADLEY=9}
    const RICOCHET_BLEED = 0.1
    var force := 0
    var net_puppet := false
    var _tow_t := 0.0
    var tows_fired := 0
    var hull_ammo
    func take_test_crate():
        if hull_ammo.crates<=0:
            return false
        hull_ammo.crates -= 1
        return true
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
    var crates := 4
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
class PlacementCard extends Control:
    var card := {"tool":0,"vehicle":true,"name":"M2A3","hull":8}
    var tex: Texture2D
    var _pic
class Tray extends Control:
    var _cards := []
    var _faction := 0
    var _sides := [[0,Rect2(10,10,57,32)]]
    var _spans := [Vector2(22,175),Vector2(231,67)]
class Game extends Control:
    var team := 0
    var force := 0
    var spectating := false
    var sandbox
    var side := 0
    var cfg = self
    var factions := [0,2]
    var _tray
    var _bar
    var command = self
    var _rts_sidebar = self
    var _grid = self
    var selected_vehicles := []
    var _dossier = self
    var _hulls := []
    var _hull_card
    var _unit_marks = self
    var _baked_for := 1.0

func check_milan(types: String):
    # The faction uses its own Marder and HUD, separate from the legacy mod.
    var folder := ProjectSettings.globalize_path("res://../bw_fraktion/")
    var model := GDScript.new()
    model.source_code = FileAccess.get_file_as_string(folder.path_join("marder.gd")).replace("extends RefCounted",types)
    assert(model.reload()==OK)
    var display := GDScript.new()
    display.source_code = FileAccess.get_file_as_string(folder.path_join("components/marder_test/display.gd")) + """
class HullReadout:
    static func guns(v): return {"tow":v._tow_t}
"""
    assert(display.reload()==OK)
    var hud = display.new()
    var cmd := Game.new()
    root.add_child(cmd)
    hud.game = cmd
    var card := Card.new()
    cmd.add_child(card)
    card.add_child(card._image)
    cmd._hull_card = card
    var v = model.Marder.new()
    cmd.add_child(v)
    v.add_child(v._mg)
    v.add_child(v._mg_muzzle)
    var a := Ammo.new()
    v.hull_ammo = a
    var id = v.get_instance_id()
    var rigs = {id:{"source":v,"tuned":true}}
    var marks := {}
    cmd._hulls = [v]
    cmd.selected_vehicles = [v]
    model.new().tune_store(rigs[id])
    assert(a.tows==3 and a.tows_max==3)
    v._fire_tow(Vector3.FORWARD*95)
    a.tows -= 1
    assert(v._tow_t==56.25)
    hud.refresh_milan_marks(rigs,marks,cmd)
    assert(marks[id][0].get_ref()==v and marks[id][1]=="RELOADING 57 s")
    v._ifv_fire(Vector3.FORWARD*95)
    assert(v._mg_rounds==1 and v._mg_belt==29 and v._tow_t==56.25 and a.tows==2)
    for state in [[2,56.25,57],[2,12.5,13],[1,0.01,1],[1,0.0,0],[0,56.25,0],[3,0.0,0]]:
        a.tows = state[0]
        v._tow_t = state[1]
        hud.refresh_selection(rigs)
        hud.refresh_milan_marks(rigs,marks,cmd)
        var row = card.vm.arms[2]
        var seconds = state[2]
        assert(row.arm==2 and row.n==state[0] and row.max==3 and row.look==0 and row.fill==0.0)
        assert(row.word==("MILAN  %d s" % seconds if seconds else "MILAN"))
        assert(marks.has(id)==(seconds>0))
        if seconds:assert(marks[id][1]=="RELOADING %d s" % seconds and marks[id][2]==0.0)
        assert(v._tow_t==state[1] and a.tows==state[0] and not card.vm.arms[0].changing)
    v._tow_t = 4.5
    card.hide()
    hud.refresh_selection(rigs)
    assert("MILAN  5 s  3/3" in hud.overlay.text)
    hud.refresh_milan_marks(rigs,marks,cmd)
    marks[id] = [weakref(v),"NO LINE",1.0]
    hud.refresh_milan_marks(rigs,marks,cmd)
    assert(marks[id][1]=="NO LINE")
    marks.clear()
    v.team = 1
    hud.refresh_milan_marks(rigs,marks,cmd)
    assert(marks.is_empty())
    v.team = 0
    hud.refresh_milan_marks(rigs,marks,cmd)
    assert(marks.has(id))
    hud.refresh_milan_marks({},marks,null)
    assert(marks.is_empty())
    hud.restore()
    cmd.free()

func _initialize(): call_deferred("run")
func run():
    var folder := OS.get_cmdline_user_args()[0]
    var src := FileAccess.get_file_as_string(folder.path_join("balance.gd"))
    var stub = load("res://koax_test.gd").STUB
    var script := GDScript.new()
    var types = "extends RefCounted\n"+TYPES+stub.substr(stub.find("class Target")).indent("    ")+"\n"
    check_milan(types)
    script.source_code = src.replace("extends RefCounted",types)
    assert(script.reload()==OK)
    var b = script.new()
    b.pricing(true)
    assert(script.RtsSettings.tool_cost[0]==358)
    b.pricing(false)
    assert(script.RtsSettings.tool_cost[0]==421)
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
    var r := {"source":v,"tuned":true}
    b.tune_store(r)
    assert(a.stow==390 and a.tows==3)
    a.stow -= 90
    a.tows -= 2
    b.tune_store(r)
    assert(a.stow==300 and a.tows==1)
    assert(is_equal_approx(v.weapon_range(),90.0))
    v._fire_tow(Vector3.ZERO)
    assert(v._tow_t==56.25)
    var round20 = script.CannonShell.new()
    var missile = script.Rocket.new()
    b.fit_round(round20)
    b.fit_round(missile)
    assert(is_equal_approx(round20.armour,70.0) and is_equal_approx(round20.harm_k,0.85))
    assert(is_equal_approx(missile.armour,85.0))
    round20.free()
    missile.free()
    v._mg_reload = 8.0
    v._ifv_fire(Vector3.ZERO)
    assert(is_equal_approx(v._mg_cd,0.208) and is_equal_approx(v._mg_reload,8.0))
    var ui := GDScript.new()
    ui.source_code = FileAccess.get_file_as_string(folder.path_join("display.gd"))
    assert(ui.reload()==OK)
    var u = ui.new()
    u.setup(folder,b.tool_id(),b)
    b.prepare_figure()
    var marks = b.figure_cache()
    var original = marks["0|bradley|9"]
    marks["0|apc|1"]=original
    marks["1|bradley|9"]=original
    u.bind_game(g)
    u.refresh({})
    assert(u.mark!=null and marks["0|bradley|9"]==u.mark and g._baked_for==0.0)
    assert(marks["0|apc|1"]==original and marks["1|bradley|9"]==original)
    g._baked_for=1.0
    u.refresh({})
    assert(g._baked_for==1.0)
    u.restore()
    assert(marks["0|bradley|9"]==original and g._baked_for==0.0)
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
    assert(a.crates==4)
    # Simulate the native dossier alternating between fresh and cached data.
    for frame in range(24):
        if frame%2==0:
            if frame>0:
                var available: bool = v.take_test_crate()
                assert(available==(frame<=8))
            b.tune_store(r)
            assert(a.crates==maxi(0,4-frame/2))
            var crate_row := {"word":"CRATES","arm":2,"n":a.crates,"max":4,"look":0,"fill":0.0}
            c.show_hull({"name":"M2A3","photo":null,"arms":[{"arm":1},{"word":"MAGAZINES","arm":2},{"word":"TOW MISSILE","arm":0},{"word":"MISSILES","arm":2},crate_row,{"word":"CABIN","arm":3}],"xp":frame})
        u.refresh_selection(rigs)
        assert(c.vm.name=="Marder 1A3" and c.vm.photo==u.icon)
        assert(c.vm.arms.size()==4 and c.vm.arms[2].arm==1)
        assert(c.vm.arms[3].n==a.crates and c.vm.arms[3].arm==2 and c.vm.xp==frame-frame%2)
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
    assert(c.label=="Bradley" and c.texture==null and c.vm.name=="M2A3" and c.vm.xp==22)
    c.show()
    c.tool = 34
    c.label = "2A7V"
    v.kind = 7
    g.selected_vehicles = [v]
    c.vm.name = "2A7V"
    var stock_photo := GradientTexture1D.new()
    c.vm.photo = stock_photo
    c.texture = stock_photo
    c._image.texture = stock_photo
    var stock_arms = c.vm.arms
    u.bind_game(g)
    u.refresh({})
    assert(u.leo_icon!=null and u.leo_icon!=u.icon and c._image.texture==u.leo_icon and c.texture==u.leo_icon and c.vm.photo==u.leo_icon)
    assert(c.label=="Leopard 2A7V" and c.vm.name==c.label and is_same(c.vm.arms,stock_arms))
    u.restore()
    assert(c.label=="2A7V" and c.vm.name=="2A7V" and c.texture==stock_photo and c.vm.photo==stock_photo and c._image.texture==stock_photo)
    g.command = null
    g.sandbox = g
    g._tray = Tray.new()
    g._bar = Tray.new()
    g.add_child(g._tray)
    g.add_child(g._bar)
    var tile := PlacementCard.new()
    tile._pic = PlacementCard.new()
    tile.add_child(tile._pic)
    g._tray.add_child(tile)
    var leo := PlacementCard.new()
    leo.card = {"name":"2A7V","vehicle":true,"hull":6,"tool":34}
    leo._pic = PlacementCard.new()
    leo.add_child(leo._pic)
    g._tray.add_child(leo)
    g._tray._cards = [tile,leo]
    var old = tile.card
    u.bind_game(g)
    u.refresh({})
    assert(leo.card.name=="Leopard 2A7V" and leo.tex==u.leo_icon and leo._pic.tex==u.leo_icon)
    assert(tile.card.name=="MARDER 1A3" and old.name=="M2A3" and tile.card.hull==8)
    assert(tile.tex==u.icon and tile._pic.tex==u.icon and u.headings.size()==2)
    g._tray._faction = 2
    u.refresh({})
    assert(leo.card.name=="2A7V" and leo.tex==null and leo._pic.tex==null)
    assert(tile.card.name=="M2A3" and tile.tex==null and tile._pic.tex==null)
    g._tray._faction = 0
    u.refresh({})
    assert(tile.tex==u.icon)
    tile.queue_free()
    g._tray._cards.clear()
    await process_frame
    u.refresh({})
    assert(u.deployment_cards.is_empty())
    u.restore()
    assert(u.headings.is_empty())
    g.free()
    print("MARDER_UI_BALANCE_OK")
    quit()

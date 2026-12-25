extends SceneTree

const TYPES = preload("res://marder_fixture.gd").TYPES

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
    var folder := ProjectSettings.globalize_path("res://../project_bundeswehr/")
    var model := GDScript.new()
    model.source_code = FileAccess.get_file_as_string(folder.path_join("marder.gd")).replace("extends RefCounted",types)
    assert(model.reload()==OK)
    var display := GDScript.new()
    display.source_code = FileAccess.get_file_as_string(folder.path_join("components/marder/display.gd")) + """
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
    var stub = load("res://coax_test.gd").STUB
    var types = "extends RefCounted\n"+TYPES+stub.substr(stub.find("class Target")).indent("    ")+"\n"
    check_milan(types)
    print("MARDER_UI_BALANCE_OK")
    quit()

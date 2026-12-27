extends SceneTree

# Exercise the faction tick, including the shop timer, without a game install.
class TestPanel extends Control:
    var game = self
    var command = self
    var selected_vehicles := []
    var team = 0
    var force = 0
    var spectating = false
    var sandbox_mode = true
    var _dossier = self
    var _hulls := []
    var _hull_card = self
    var vm := {}
    var updates := 0
    func show_hull(data):
        updates += 1
        vm = data

class Hull extends Node:
    var bw_belt = 200
    var bw_spare = 1800
    var bw_rest = 0.
    var dead = false
    var team = 0
    var force = 0
    var hull_ammo = self
    var kind = 9
    var tows = 4
    var tows_max = 4
    var stow = 370
    var stow_max = 370
    var _mg_belt = 30
    var _mg_reload = 0.0
    var seconds = 0
    func tow_reload_seconds(): return seconds
    func belt_size(_kind): return 30

class Remote:
    var net:
        get: return self
    var update
    func tick(): pass
    func is_client(): return true
    func mk20_readout(_v): return update

# The stock Bradley restores both weapons when a supply cycle completes.
const SUPPLY_STUB = """
extends RefCounted
class BradleyStore:
    var veh = {"_mg_belt": 0}
    var tows := 0
    var tows_max := 4
    func _load(_delta: float) -> void:
        tows = tows_max
        veh._mg_belt = 30
    func dry() -> bool:
        return tows == 0 and veh._mg_belt == 0
"""

func _initialize():
    check.call_deferred()

func check():
    quit(1)
    var chassis = FileAccess.get_file_as_string("res://../project_bundeswehr/components/wiesel/chassis.gd")
    var store = chassis.get_slice('class MissileStore extends "res://scripts/vehicles/hull_ammo.gd":', 1).get_slice("\nclass ", 0)
    var supply = GDScript.new()
    supply.source_code = SUPPLY_STUB + "class MissileStore extends BradleyStore:" + store
    assert(supply.reload() == OK)
    var ammo = supply.get_script_constant_map().MissileStore.new()
    for left in [3, 0]:
        ammo.tows = left
        assert(ammo.dry() == (left == 0))
        assert(is_equal_approx(ammo.missing(), 0.1 * (4 - left)))
        ammo._load(1.0)
        assert(ammo.tows == 4 and ammo.veh._mg_belt == 0 and not ammo.dry())
    ammo.tows = 0
    ammo.veh._mg_belt = 30
    assert(ammo.dry())

    var panel = TestPanel.new()
    root.add_child(panel)
    var wiesel = load("res://../project_bundeswehr/components/wiesel/main.gd").new()
    panel.add_child(wiesel)
    wiesel.session = panel
    wiesel.registry = load("res://../project_bundeswehr/components/wiesel/registry.gd").new()
    for id in ["bw_wiesel_mk20", "bw_wiesel_tow"]:
        var hull = Hull.new()
        panel.add_child(hull)
        hull.set_meta("bw_unit_id", id)
        var tow = id == "bw_wiesel_tow"
        wiesel.models[id] = {"missile":tow}
        wiesel.icons[id] = ImageTexture.new()
        wiesel.registry.definitions[id] = {"title":id, "note":"test"}
        panel._hulls = [hull]
        wiesel.cooldown = 0.15
        for frame in 48:
            if frame % 2 == 0:
                panel.vm = {"name":"M2A3", "arms":[{}, {"word":"TOW MISSILE"}], "xp":frame}
            # Change the count on both cached and freshly rebuilt cards.
            var remaining = absi(4 - frame % 8)
            hull.tows = remaining
            hull._mg_belt = 30 - frame % 31
            hull._mg_reload = 1.0 if hull._mg_belt == 0 else 0.0
            wiesel.tick(1.0 / 60)
            assert(panel.vm.name == id and panel.vm.photo == wiesel.icons[id])
            assert(panel.vm.arms.size() == 1)
            var row = panel.vm.arms[0]
            if tow:
                assert(row.word == "TOW" and row.arm == 2)
                assert(row.n == remaining and row.max == 4 and row.look == 0 and row.fill == 0.0)
                assert(not row.has("frac"))
            else:
                assert(row.word == "20 mm  %d + 370" % hull._mg_belt and row.arm == 1)
                assert(is_equal_approx(row.frac, hull._mg_belt / 30.0))
                assert(row.changing == (hull._mg_belt == 0))
            assert(panel.vm.xp == frame - frame % 2)
            var updates = panel.updates
            wiesel.tick(1.0 / 60)
            assert(panel.updates == updates)
        var key = hull.get_instance_id()
        var marks = {key:[weakref(hull), "OUT OF AMMO", 12.0]}
        hull.tows = 3
        hull.seconds = 13
        wiesel.refresh_tow_marks(marks)
        if tow:
            assert(marks[key][1] == "RELOADING 13 s")
            wiesel.tick(0.01)
            assert(panel.vm.arms[0].word == "TOW  13 s" and panel.vm.arms[0].n == 3)
            hull.seconds = 1
            wiesel.refresh_tow_marks(marks)
            assert(marks[key][1] == "RELOADING 1 s")
            hull.seconds = 0
            wiesel.refresh_tow_marks(marks)
            assert(not marks.has(key))
            marks[key] = [weakref(hull), "NO LINE", 12.0]
            wiesel.refresh_tow_marks(marks)
            assert(marks[key][1] == "NO LINE")
            panel.selected_vehicles = [hull]
            hull.seconds = 13
            wiesel.refresh_tow_marks(marks,panel)
            assert(marks[key][1] == "NO LINE")
            marks.clear()
            wiesel.refresh_tow_marks(marks,panel)
            assert(marks[key][1] == "RELOADING 13 s")
            hull.seconds = 1
            wiesel.refresh_tow_marks(marks,panel)
            assert(marks[key][1] == "RELOADING 1 s")
            panel.selected_vehicles.clear()
            wiesel.refresh_tow_marks(marks,panel)
            assert(not marks.has(key))
            panel.selected_vehicles = [hull]
            panel.force = 1
            wiesel.refresh_tow_marks(marks,panel)
            assert(not marks.has(key))
            panel.force = 0
            wiesel.refresh_tow_marks(marks,panel)
            marks[key] = [weakref(hull), "NO LINE", 12.0]
            wiesel.fill_tow_countdowns(marks,null)
            assert(marks[key][1] == "NO LINE")
        else:
            assert(marks[key][1] == "OUT OF AMMO")
            # A native snapshot can round reserve up to a whole magazine.
            hull._mg_belt = 30
            hull.stow = 390
            wiesel.link = Remote.new()
            wiesel.tick(0.01)
            assert(panel.vm.arms[0].word == "20 mm  30 + 370")
            for state in [[21,370,false],[0,370,true],[30,340,false],[10,0,false],[0,0,false],[30,370,false]]:
                wiesel.link.update = {"belt":state[0],"reserve":state[1],"changing":state[2]}
                wiesel.tick(0.01)
                var row = panel.vm.arms[0]
                assert(row.word == "20 mm  %d + %d" % [state[0],state[1]])
                assert(is_equal_approx(row.frac,state[0]/30.0) and row.changing == state[2])
                assert(hull._mg_belt == 30 and hull.stow == 390)
            wiesel.link = null
        panel.vm = {"name":"Other", "arms":[]}
        panel._hulls = [hull, panel]
        wiesel.tick(0.2)
        panel._hulls = [panel]
        wiesel.tick(0.2)
        assert(panel.vm.name == "Other" and panel.vm.arms.is_empty())
    var puma_script=GDScript.new()
    var text=FileAccess.get_file_as_string("res://../project_bundeswehr/components/puma/main.gd")
    puma_script.source_code="extends RefCounted\n"+text.substr(text.find("func dossier(")).replace("HullReadout.guns(v).tow","v.seconds")
    assert(puma_script.reload()==OK)
    wiesel.puma=puma_script.new()
    wiesel.models["bw_puma_s1"]=wiesel.puma
    wiesel.icons["bw_puma_s1"]=ImageTexture.new()
    wiesel.registry.definitions["bw_puma_s1"]={"title":"Puma S1","note":"Puma"}
    var puma=Hull.new()
    panel.add_child(puma)
    puma.set_meta("bw_unit_id","bw_puma_s1")
    panel._hulls=[puma]
    panel.vm={"name":"Bradley","arms":[{"arm":1}],"passengers":6,"xp":12}
    puma.stow=330
    puma.tows=2
    wiesel._refresh_dossier(panel)
    assert(panel.vm.name=="Puma S1" and panel.vm.passengers==6 and panel.vm.xp==12)
    assert(panel.vm.arms[0].word=="MK30  30 + 330")
    assert(panel.vm.arms[1].word=="MG4  200 + 1800")
    assert(panel.vm.arms[2].word=="MELLS" and panel.vm.arms[2].n==2 and panel.vm.arms[2].max==2)
    puma.set_meta("bw_puma_readout",[0,300,true,0,1600,true,1])
    puma.seconds=1
    wiesel._refresh_dossier(panel)
    assert(panel.vm.arms[0].changing and panel.vm.arms[1].changing)
    assert(panel.vm.arms[2].word=="MELLS  1 s" and panel.vm.arms[2].n==1)
    assert(puma.stow==330 and puma.bw_belt==200 and puma.tows==2)
    print("WIESEL_HUD_OK")
    quit(0)

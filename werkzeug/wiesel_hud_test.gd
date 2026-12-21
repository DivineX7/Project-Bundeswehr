extends SceneTree

# Exercise the faction tick, including the shop timer, without a game install.
class TestPanel extends Control:
    var game = self
    var command = self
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
    var dead = false
    var hull_ammo = self
    var kind = 9
    var tows = 4
    var tows_max = 4
    var stow = 390
    var _mg_belt = 30
    var _mg_reload = 0.0
    func belt_size(_kind): return 30

func _initialize():
    check.call_deferred()

func check():
    quit(1)
    var panel = TestPanel.new()
    root.add_child(panel)
    var wiesel = load("res://../bw_fraktion/components/wiesel/main.gd").new()
    panel.add_child(wiesel)
    wiesel.session = panel
    wiesel.registry = load("res://../bw_fraktion/components/wiesel/registry.gd").new()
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
                assert(row.word == "20 mm  %d + 390" % hull._mg_belt and row.arm == 1)
                assert(is_equal_approx(row.frac, hull._mg_belt / 30.0))
                assert(row.changing == (hull._mg_belt == 0))
            assert(panel.vm.xp == frame - frame % 2)
            var updates = panel.updates
            wiesel.tick(1.0 / 60)
            assert(panel.updates == updates)
        panel.vm = {"name":"Other", "arms":[]}
        panel._hulls = [hull, panel]
        wiesel.tick(0.2)
        panel._hulls = [panel]
        wiesel.tick(0.2)
        assert(panel.vm.name == "Other" and panel.vm.arms.is_empty())
    print("WIESEL_HUD_OK")
    quit(0)

extends SceneTree

const ART = [
    "marder/Marder-Icon.png", "pzh2000/PzH2000-Mark.png",
    "wiesel/MK20.png", "wiesel/TOW.png", "wiesel/MK20-Mark.png", "wiesel/TOW-Mark.png",
    "puma/Puma.png", "puma/Puma-Mark.png"
]

class TestPanel extends Control:
    var _hull_card = self
    var _photo = self
    var tex = ImageTexture.new()
    var region = Rect2(.1,.2,.3,.4)
    var _roster = self
    var _hulls := []
    var rows := []

class Hull extends Node:
    var dead := false
    var kind := 0

func _initialize():
    call_deferred("run")

func run():
    quit(1)
    var bar = preload("res://fleet_cards_fixture.gd").new()
    var cards = bar.create()
    var folder = bar.mod_dir.path_join("components")
    var files = ART.duplicate()
    for data in cards.CARDS.values():
        if not data[2].is_empty():
            files.append(data[1]+"/"+data[2])
    for name in files:
        var texture = bar.load_texture(folder.path_join(name))
        assert(texture.get_width()>0 and texture.get_image().get_used_rect().has_area())
    for component in DirAccess.get_directories_at(folder):
        for file in DirAccess.get_files_at(folder.path_join(component)):
            if file.ends_with(".png"):
                assert(component+"/"+file in files, "Unregistered card "+file)

    var portraits = load(bar.mod_dir.path_join("portraits.gd")).new()
    var variants = {"bw_wiesel_tow":{"title":"Wiesel 1 TOW"}}
    portraits.fleet = {"models":{},"cards":cards,"session":{"wiesel":{"registry":{"definitions":variants}}}}
    portraits.marder = {}
    var panel = TestPanel.new()
    root.add_child(panel)
    for i in 4:
        var hull = Hull.new()
        hull.kind = cards.V.APACHE
        panel.add_child(hull)
        panel._hulls.append(hull)
        portraits.fleet.models[hull.get_instance_id()] = hull.kind
        panel.rows.append({"hull":true,"body":hull,"name":"AH-64","index":i})
    var original = panel.rows.duplicate(true)
    for i in 2:
        panel.rows = original.duplicate(true)
        portraits._sync_group(panel)
        for n in 4:
            assert(panel.rows[n].name=="Tiger UHT" and panel.rows[n].index==n)
    # A new selection produces fresh native rows for the current hulls.
    var wiesel = Hull.new()
    panel.add_child(wiesel)
    wiesel.set_meta("bw_unit_id","bw_wiesel_tow")
    panel._hulls[0] = wiesel
    original[0] = {"hull":true,"body":wiesel,"name":"Bradley","index":0}
    panel.rows = original.duplicate(true)
    panel.rows.reverse()
    portraits._sync_group(panel)
    assert(panel.rows.back().name=="Wiesel 1 TOW")
    panel._hulls.resize(1)
    portraits._sync_group(panel)
    panel.rows.reverse()
    assert(panel.rows==original)
    # Refresh the card twice, then return it to the native crop and picture.
    var stock = panel.tex
    var crop = panel.region
    var tiger = original[1].body
    for tool in cards.CARDS:
        var spec = cards.CARDS[tool]
        if spec[3]<0 or spec[2].is_empty(): continue
        tiger.kind = spec[3]
        panel._hulls = [tiger]
        assert(portraits._group_title(tiger)==spec[0])
        for refresh in 2:
            panel.tex = stock
            portraits._sync(panel)
            assert(panel.tex==portraits.portraits[cards.icon(tool)])
            assert(panel.tex.get_size()==Vector2(480,312) and panel.region==Rect2(0,0,1,1))
        panel._hulls.clear()
        portraits._sync(panel)
        assert(panel.tex==stock and panel.region==crop)
    portraits.close()
    panel.free()
    cards.clear()
    print("ICON_TEST_DONE failures=0")
    quit(0)

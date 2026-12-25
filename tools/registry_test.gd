extends SceneTree

class Hull extends Node:
    var kind := 9
    var force := -1
    var men_paid := -1
    var fitted := false

class Factory extends RefCounted:
    var hp := 100
    var team := 0
    var last_force := 3
    var last_paid := Vector2(350,2)
    var rally := Vector3.ZERO
    func spawn_point(): return Vector3.ONE

class World extends Node:
    var vehicles := []
    var mode := "ok"
    var rallied = null
    func spawn_rts_vehicle(_team,pos,kind,_site):
        assert(kind == 9 and pos == Vector3.ONE)
        if mode == "null": return null
        var hull = Hull.new()
        add_child(hull)
        if mode == "wrong": hull.kind = 8
        vehicles.append(hull)
        return hull
    func send_to_rally(hull,_site,_kind): rallied = hull
    func fit(hull):
        assert(hull.get_meta("bw_unit_id") in ["bw_wiesel_mk20","bw_wiesel_tow"])
        if mode == "fail": return false
        hull.fitted = true
        return true

func _initialize():
    run.call_deferred()

func run():
    quit(1)
    var folder = ProjectSettings.globalize_path("res://../bw_fraktion/components/wiesel").simplify_path()
    var reg = load(folder.path_join("registry.gd")).new()
    var world = World.new()
    root.add_child(world)
    var site = Factory.new()
    assert(not reg.register_vehicle({}))
    for variant in ["mk20","tow"]:
        var script = GDScript.new()
        script.source_code = FileAccess.get_file_as_string(folder.path_join(variant+".gd")).replace("Vehicle.Kind.BRADLEY","9").replace("CommandLayer.Tool.BRADLEY","4")
        assert(script.reload()==OK)
        var spec = script.new().definition(world)
        var id = "bw_wiesel_"+variant
        assert(spec.id==id and spec.price==(350 if variant=="mk20" else 500) and spec.crew==2)
        assert(reg.register_vehicle(spec) and not reg.register_vehicle(spec))
        assert(reg.definitions[id].is_read_only())
        for mode in ["null","wrong","fail"]:
            world.mode = mode
            var before = world.vehicles.duplicate()
            assert(not reg.deliver(id,world,site) and world.vehicles==before)
        world.mode = "ok"
        site.last_paid = Vector2(spec.price,spec.crew)
        assert(reg.deliver(id,world,site))
        var hull = world.vehicles.back()
        assert(hull.fitted and hull.force == 3 and hull.men_paid == 2 and world.rallied == hull)
        assert(not reg.configure(id,hull))
    assert(world.vehicles.size()==2)
    print("REGISTRY_OK")
    quit(0)

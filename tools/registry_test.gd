extends SceneTree

class Loader extends RefCounted:
    signal mods_changed
    var mods = {"bw_fraktion": {"status": "loaded"}}
    var starts := 0
    var warnings := 0
    func get_se(): return self
    func get_game(): return null
    func is_in_match(): return false
    func register_setting(_key, _setting): pass
    func log_info(_message): pass
    func log_warn(_message): warnings += 1
    func notify(_text, _kind, _duration): pass
    func load_script(path):
        if path != "units.gd": return null
        starts += 1
        return GDScript.new()

func check_upgrade():
    # Stand in for game globals that are absent from this headless project.
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/main.gd")
    var source = FileAccess.get_file_as_string(path)
    source = source.replace("MatchConfig.Mode.RTS","1").replace("MatchConfig.Mode.SANDBOX","2")
    source = source.replace("Game.faction_of(team)","team").replace("Faction.Kind.BLUE","0")
    var entry = GDScript.new()
    entry.source_code = source.replace("UnitWord.marks","null")
    assert(entry.reload()==OK)
    var mod = entry.new()
    var loader = Loader.new()
    mod._mod_init(loader)
    loader.mods_changed.emit()
    assert(loader.starts==0 and loader.warnings==1 and not mod.is_processing())
    loader.mods.bw_fraktion.status = "disabled"
    loader.mods_changed.emit()
    loader.mods_changed.emit()
    assert(loader.starts==1 and mod.is_processing())
    loader.mods.bw_fraktion.status = "loaded"
    loader.mods_changed.emit()
    assert(not mod.is_processing() and mod.session_script==null)
    loader.mods.clear()
    loader.mods_changed.emit()
    assert(loader.starts==2 and mod.is_processing())
    mod._mod_unload()
    assert(loader.mods_changed.get_connections().is_empty())
    mod.free()

class Lobby extends VBoxContainer:
    var _match_rows = self
    var _body = self
    var factions = [0, 0]
    var direction = 1
    var mask = 0
    func in_lobby(): return true
    func i_am_owner(): return true
    func rts(): return true
    func sandbox(): return false
    func rts_data(_key): return str(mask)
    func set_rts_data(_key, value): mask = int(value)
    func stock_step(side):
        factions[side] = posmod(factions[side] + direction, 3)

static func multiplayer_script(split: bool):
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/multiplayer.gd")
    var source = FileAccess.get_file_as_string(path)
    source = source.replace("MatchConfig.Mode.RTS","1").replace("MatchConfig.Mode.SANDBOX","2")
    source = source.replace("Faction.Kind.BLUE","0").replace("Faction.Kind.REBELS","2")
    source = source.replace("MpSplit.child",str(split)).replace("NetLobby.i","null")
    source = source.replace("SandboxLobby.summary()", '""').replace("RtsLobby.armies(room)","room.factions")
    var script = GDScript.new()
    script.source_code = source.replace("StepWay.way","room.direction")
    assert(script.reload()==OK)
    return script

func check_lobby_arrows():
    var mp = multiplayer_script(true).new()
    var lobby = Lobby.new()
    mp.allowed = true
    mp.room = lobby
    mp.lobby_page = lobby
    for side in [0,1]:
        var row = Button.new()
        row.text = ["West","East"][side]
        row.add_child(Label.new())
        lobby.add_child(row)
        row.pressed.connect(lobby.stock_step.bind(side))
    for side in [0,1]:
        # Keep the other side on Bundeswehr throughout both full cycles.
        var other = 1 << (1-side)
        lobby.mask = other
        var names = ["BLUE","RED","REBELS","BUNDESWEHR"]
        var index = 0
        for direction in [-1,1]:
            lobby.direction = direction
            for step in 4:
                var button = lobby.get_child(side)
                button.get_child(0).text = names[lobby.factions[side]]
                mp._refresh_rows()
                assert(button.get_child(0).text==names[index])
                button.pressed.emit()
                index = posmod(index+direction,4)
                assert(lobby.mask==(3 if index==3 else other))
                assert(lobby.factions[side]==(0 if index==3 else index))
                mp._clear_rows()
                assert(button.pressed.is_connected(lobby.stock_step.bind(side)))
    lobby.free()

func check_ai_orders():
    # Capture what the real faction filter forwards to Defilade's commander.
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/catalog.gd")
    var source = FileAccess.get_file_as_string(path)
    var start = source.find("class Procurement extends RtsCommander:")
    var end = source.find("\nfunc install(", start)
    assert(start >= 0 and end > start)
    var script = GDScript.new()
    script.source_code = """
class RtsCommander:
    var orders = []
    func _unit_tool(_trainer, unit): return unit
    func _unit_allowed(_team, _trainer, _unit): return true
    func _order_unit(team:int, trainer:int, unit:int, hold:float, shed:Node=null) -> bool:
        orders.append([team, trainer, unit, hold, shed])
        return true
""" + source.substr(start, end-start)
    assert(script.reload()==OK)
    var commander = script.Procurement.new()
    var barracks = Node.new()
    for side in [0,1]:
        commander.bw = {"sides":[side], "ai":[7]}
        commander.orders.clear()
        assert(commander._order_unit(side, 2, 7, 0.5, barracks))
        assert(commander._order_unit(side, 2, 7, 1.0))
        assert(not commander._order_unit(side, 2, 8, 0.0, barracks))
        assert(commander._order_unit(1-side, 2, 8, 0.0, barracks))
        assert(commander.orders == [[side, 2, 7, 0.5, barracks], [side, 2, 7, 1.0, null],
            [1-side, 2, 8, 0.0, barracks]])
    barracks.free()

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
        assert(hull.get_meta("bw_unit_id") in ["bw_wiesel_mk20","bw_wiesel_tow","bw_puma_s1"])
        if mode == "fail": return false
        hull.fitted = true
        return true

func _initialize():
    run.call_deferred()

func run():
    quit(1)
    check_upgrade()
    check_lobby_arrows()
    check_ai_orders()
    var folder = ProjectSettings.globalize_path("res://../project_bundeswehr/components/wiesel").simplify_path()
    var reg = load(folder.path_join("registry.gd")).new()
    var world = World.new()
    root.add_child(world)
    var site = Factory.new()
    assert(not reg.register_vehicle({}))
    for variant in ["mk20","tow","puma"]:
        var script = GDScript.new()
        script.source_code = FileAccess.get_file_as_string(folder.path_join(variant+".gd")).replace("Vehicle.Kind.BRADLEY","9").replace("CommandLayer.Tool.BRADLEY","4")
        assert(script.reload()==OK)
        var spec = script.new().definition(world)
        var id = "bw_puma_s1" if variant=="puma" else "bw_wiesel_"+variant
        assert(spec.id==id and spec.price=={"mk20":350,"tow":500,"puma":950}[variant])
        assert(spec.crew==(3 if variant=="puma" else 2))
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
        assert(hull.fitted and hull.force == 3 and hull.men_paid == spec.crew and world.rallied == hull)
        assert(not reg.configure(id,hull))
    assert(world.vehicles.size()==3)
    var fixture=load("res://puma_fixture.gd").new()
    assert(fixture.verify(root))
    print("REGISTRY_OK")
    quit(0)

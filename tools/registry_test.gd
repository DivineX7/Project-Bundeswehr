extends SceneTree

class Loader extends RefCounted:
    signal mods_changed
    var mods = {"bw_fraktion": {"status": "loaded"}}
    var mod_dir = ProjectSettings.globalize_path("res://../project_bundeswehr").simplify_path()
    var starts := 0
    var warnings := 0
    var errors := []
    var game
    var playing := false
    var online := false
    func get_se(): return self
    func get_game(): return game
    func is_in_match(): return playing
    func is_online_mp(): return online
    func get_player_team(): return game.player_team
    func register_setting(_key, _setting): pass
    func log_info(_message): pass
    func log_warn(_message): warnings += 1
    func log_error(message): errors.append(message)
    func notify(_text, _kind, _duration): pass
    func load_script(path):
        if path == "selector/bw_selector.gd":return load(mod_dir.path_join(path))
        if path != "units.gd": return null
        starts += 1
        return GDScript.new()

static func faction_script():
    # Stand in for game globals that are absent from this headless project.
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/main.gd")
    var source = FileAccess.get_file_as_string(path)
    source = source.replace("MatchConfig.Mode.RTS","1").replace("MatchConfig.Mode.SANDBOX","2")
    source = source.replace("Game.faction_of(team)","g.cfg.factions[team]").replace("Faction.Kind.BLUE","0")
    var entry = GDScript.new()
    entry.source_code = source.replace("UnitWord.marks","null")
    assert(entry.reload()==OK)
    return entry

func check_upgrade():
    var mod = faction_script().new()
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

func _entry_script():
    # DefiladeSE compiles each entry separately, without setting resource_path.
    var entry = GDScript.new()
    entry.source_code = """
extends RefCounted
class OtherCommand:
    pass
class Hooks:
    class General:
        pass
"""
    assert(entry.reload()==OK)
    return entry

func check_script_conflicts():
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/script_conflicts.gd")
    var reporter = GDScript.new()
    reporter.source_code = FileAccess.get_file_as_string(path)
    assert(reporter.reload()==OK)
    var entry = _entry_script()
    var mods = {
        "unrelated": {"status":"loaded", "script":_entry_script(), "dir":"user://mods/demo"},
        "disabled": {"status":"disabled", "script":entry},
        "test_mod": {"status":"loaded", "script":entry, "dir":"user://mods/demo_plus",
            "manifest":{"name":"Test Mod", "version":"1.2.3", "entry":"hooks.gd"}},
    }
    var classes = entry.get_script_constant_map()
    var supply = GDScript.new()
    supply.resource_path = "user://mods/demo_plus/units/supply.gd"
    var conflicts = {
        "game.command (CommandLayer)":classes.OtherCommand,
        "game.supply (SupplyNet)":supply,
        "game.rts_commander (RtsCommander)":classes.Hooks.get_script_constant_map().General,
    }
    var message = reporter.describe(conflicts, mods)
    assert("game.command (CommandLayer) -> script=hooks.gd::OtherCommand" in message)
    assert("game.supply (SupplyNet) -> script=units/supply.gd" in message)
    assert("game.rts_commander (RtsCommander) -> script=hooks.gd::Hooks::General" in message)
    assert(message.count("mod=Test Mod (test_mod v1.2.3)")==3)
    assert("unrelated" not in message and "disabled" not in message)
    assert("script=hooks.gd, mod=Test Mod" in reporter.describe({"test":entry},mods))
    assert("mod=unknown" in reporter.describe({"test":_entry_script()},mods))
    assert("script=missing, mod=unknown" in reporter.describe({"test":null},mods))
    mods["second"] = mods.test_mod
    assert("ambiguous" in reporter.describe({"test":classes.OtherCommand},mods))
    check_catalog_bridge(reporter.new())

func check_catalog_bridge(bridge):
    # Mirror SE's in-memory entry and an on-disk native class. The test runner
    # gives each invocation a private user:// directory.
    var stock = FileAccess.open("user://stock.gd", FileAccess.WRITE)
    stock.store_string("extends RefCounted\nfunc quote():return 7\n")
    stock.close()
    var entry = GDScript.new()
    entry.source_code = """
extends RefCounted
class OtherCommand extends "user://stock.gd":
    var calls := 0
    func quote():
        calls += 1
        return super.quote() + 3
class Occupied extends "user://stock.gd":
    var bw
"""
    var file = FileAccess.open("user://entry.gd", FileAccess.WRITE)
    file.store_string(entry.source_code)
    file.close()
    assert(entry.reload(false)==OK)
    var catalog = GDScript.new()
    catalog.source_code = """
extends RefCounted
const CommandLayer = preload("user://stock.gd")
class Shop extends CommandLayer:
    var bw
    func quote():return super.quote() * 2
"""
    assert(catalog.reload(false)==OK)
    var loader = Loader.new()
    loader.mods = {"extra":{"status":"loaded","script":entry,"dir":"user://",
        "manifest":{"name":"Extra","entry":"entry.gd","version":"1"}}}
    var scripts = entry.get_script_constant_map()
    var slot = "game.command (CommandLayer)"
    var spec = {"script":scripts.OtherCommand,"hook":"Shop","name":"CommandLayer","base":load("user://stock.gd")}
    var result = bridge.compose(catalog,{slot:spec},loader)
    assert(result and loader.errors.is_empty())
    var hook = result.get_script_constant_map().Shop
    assert(hook.get_base_script()==scripts.OtherCommand)
    var command = hook.new()
    assert(command.quote()==20 and command.calls==1)
    assert(entry.resource_path.is_empty())
    assert(bridge.compose(catalog,{slot:spec.duplicate()},loader)==result)
    assert("entry.gd::OtherCommand" in bridge.details)
    loader.mods.extra.status="disabled"
    assert(not bridge.compose(catalog,{slot:spec},loader))
    assert("mod=unknown" in loader.errors.back())
    loader.mods.extra.status="loaded"
    # Refuse a conflicting field, an unrelated base or an unknown script.
    for bad in [scripts.Occupied,entry,_entry_script().get_script_constant_map().OtherCommand]:
        var invalid = spec.duplicate()
        invalid.script = bad
        assert(not bridge.compose(catalog,{slot:invalid},loader))
        assert(slot in loader.errors.back())
    assert(loader.errors.size()==4 and entry.resource_path.is_empty())
    assert(scripts.OtherCommand.new().quote()==10)
    check_helipad_hook(bridge, spec.base)

func check_helipad_hook(bridge, stock):
    # The generated script has no path and is not an inner class. Several
    # modules have identical source, but only one owns the installed script.
    var entry = GDScript.new()
    entry.source_code = """
extends RefCounted
const PAD_HOOK_META = &"bosch_pad_callin_hook"
const PAD_HOOK_SRC = 'extends "%s"\\nfunc quote():return super.quote() + 4\\n'
var _pad_hook
var _pad_hook_base
var train
"""
    assert(entry.reload()==OK)
    var holder = entry.new()
    var pad = GDScript.new()
    pad.source_code = holder.PAD_HOOK_SRC % stock.resource_path
    assert(pad.reload(false)==OK)
    holder._pad_hook = pad
    holder._pad_hook_base = stock
    var net = pad.new()
    net.set_meta(holder.PAD_HOOK_META, pad)
    var loader = Loader.new()
    loader.game = {"supply":net}
    var record = {"status":"loaded","script":entry,"instance":holder}
    var other = entry.new()
    loader.mods = {"bosch_ah1z":record, "bosch_apache":{"status":"loaded","script":entry,"instance":other}}
    var catalog = GDScript.new()
    catalog.source_code = """
extends RefCounted
const SupplyNet = preload("user://stock.gd")
class Prices extends SupplyNet:
    var bw
    func quote():return super.quote() * 2
"""
    assert(catalog.reload(false)==OK)
    var changes = {"game.supply (SupplyNet)":{"name":"SupplyNet","hook":"Prices","script":pad,"base":stock}}
    var combined = bridge.compose(catalog,changes,loader)
    assert(combined and loader.errors.is_empty())
    var prices = combined.get_script_constant_map().Prices
    assert(prices.get_base_script()==pad and prices.new().quote()==22)
    assert("main.gd::pad_hook_tick" in bridge.details and "bosch_ah1z" in bridge.details and "apache" not in bridge.details)
    assert(pad.resource_path.is_empty() and bridge.compose(catalog,changes,loader)==combined)
    # Revalidate the live node and ownership even if a catalog is cached.
    net.set_meta(holder.PAD_HOOK_META,stock)
    assert(not bridge.compose(catalog,changes,loader))
    net.set_meta(holder.PAD_HOOK_META,pad)
    holder._pad_hook_base = null
    assert(not bridge.compose(catalog,changes,loader))
    holder._pad_hook_base = stock
    loader.mods.bosch_apache = record
    assert(not bridge.compose(catalog,changes,loader) and "ambiguous" in loader.errors.back())
    loader.mods = {"boschs_mi28nm":{"status":"loaded","script":entry,"instance":other}}
    assert(not bridge.compose(catalog,changes,loader))
    other.train = holder
    assert(bridge.compose(catalog,changes,loader)==combined and "mi28_train.gd::pad_hook_tick" in bridge.details)
    assert(pad.resource_path.is_empty() and net.get_script()==pad and net.quote()==11)

class CatalogAdapter:
    var swaps := 0
    func swap(obj,base,replacement):
        assert(obj.get_script()==base or obj.get_script().get_base_script()==base)
        obj.set_script(replacement)
        swaps += 1

func check_catalog_install():
    # Compile the actual install/restore path with stand-ins for game globals.
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/catalog.gd")
    var source = FileAccess.get_file_as_string(path)
    var script = GDScript.new()
    script.source_code = """
extends RefCounted
class SupplyNet:
    pass
class CommandLayer:
    var _rts_sidebar
class RtsCommander:
    pass
class Prices extends SupplyNet:
    var bw
class Shop extends CommandLayer:
    var bw
class Procurement extends RtsCommander:
    var bw
class OtherCommand extends CommandLayer:
    pass
var sides
var barracks_cards = {}
var shared_tools = {}
var supply
var commands
var commander
var adapter
var custom_command
var custom_commander
func bind_sidebar(_bar):pass
""" + source.substr(source.find("static func overrides("))
    assert(script.reload(false)==OK)
    var types = script.get_script_constant_map()
    var game = {"supply":types.SupplyNet.new(),"command":types.CommandLayer.new(),"rts_commander":null}
    for sides in [[0],[1],[0,1]]:
        var catalog = script.new()
        var adapter = CatalogAdapter.new()
        assert(script.overrides(game).is_empty())
        assert(catalog.install(game,sides,adapter))
        assert(game.supply.bw==catalog and game.command.bw==catalog and catalog.sides==sides)
        catalog.restore()
        assert(script.overrides(game).is_empty())
        game.rts_commander=types.RtsCommander.new()
    var adapter = CatalogAdapter.new()
    game.command = types.OtherCommand.new()
    var changes = script.overrides(game)
    assert(changes.size()==1 and changes["game.command (CommandLayer)"].script==types.OtherCommand)
    assert(not script.new().install(game,[0],adapter) and adapter.swaps==0)
    assert(game.command.get_script()==types.OtherCommand)

class TestNetGame extends Node:
    signal match_offered(desc)
    signal match_ended(reason)
    signal closed(reason)
    var net_game = self
    var describe_match = _describe
    var fingerprint = _fingerprint
    var host := false
    var client := false
    func is_host(): return host
    func is_client(): return client
    func _describe(): return {}
    func _fingerprint(): return {"map":81752}

func check_fingerprint_chain(mp):
    var game = TestNetGame.new()
    game.name = "NetSession"
    var parent = Node.new()
    parent.add_child(game)
    game.net_game = parent
    mp.bind_game(game)
    # Like ROE 3.11, wrap the first typed Callable that points to NetGame.
    for prop in mp.get_property_list():
        if prop.type!=TYPE_CALLABLE:continue
        var base = mp.get(prop.name)
        if base.get_object()!=game:continue
        mp.set(prop.name,func():return base.call().merged({"roe":true}))
        break
    assert(game.describe_match.call().is_empty())
    assert(game.fingerprint.call()=={"map":81752,"roe":true})
    mp._disconnect()
    assert(game.describe_match==game._describe)
    parent.free()

class SideMark extends Control:
    var on := false
    var colour: Color

class SkirmishMenu extends VBoxContainer:
    signal play_pressed(map)
    var player_team = 0
    var tester_menu = self
    var _single_page = VBoxContainer.new()
    var _side_page = VBoxContainer.new()
    var _side_buttons = []
    var _side_marks = [SideMark.new()]
    var enemy = Button.new()
    var faction_idx = 0
    var enemy_idx = 0
    var _net_role = false
    var _on_net = false
    var _on_host = false
    var _on_join = false
    var _on_lobby = false
    var host = false
    var infantry = false
    var three_sides = false
    var spectate = false
    var cfg
    var command = true
    var supply = true
    var match_over = false

    func _init():
        add_child(_single_page)
        _single_page.hide()
        add_child(_side_page)
        for word in ["BLUFOR","REDFOR","REBELS"]:
            var row = HBoxContainer.new()
            var button = Button.new()
            button.text = word
            button.pressed.connect(_pick.bind(_side_buttons.size()))
            _side_page.add_child(row)
            row.add_child(button)
            _side_buttons.append(button)
        _side_buttons[0].add_child(_side_marks[0])
        enemy.add_child(Label.new())
        enemy.pressed.connect(_cycle_enemy)
        _side_page.add_child(enemy)

    func _pick(index):
        faction_idx = index
        _mark_side()

    func _mark_side(): _side_marks[0].on = faction_idx == 0
    func _cycle_enemy(): enemy_idx = (enemy_idx + 1) % 3
    func is_host(): return host

func check_skirmish_selection():
    var mod = faction_script().new()
    mod.api = Loader.new()
    mod.api.mods.clear()
    var menu = SkirmishMenu.new()
    root.add_child(menu)
    mod._update_menu(menu)
    mod._mode(true)
    mod._update_menu(menu)
    for side in [0,1]:
        if side == 0:
            mod.option.pressed.emit()
        else:
            menu._side_buttons[1].pressed.emit()
            menu.enemy.pressed.emit()
        # Seats and the map list hide the side page and redraw native BLUE.
        for visit in 2:
            menu._side_page.hide()
            mod._update_menu(menu)
            assert(not mod.side_row.visible)
            menu._mark_side()
            menu._side_page.show()
            mod._update_menu(menu)
            assert(mod.selected == (side == 0) and mod.enemy_bw == (side == 1))
            assert(mod.option.get_node("Mark").on == (side == 0) and not menu._side_marks[0].on)
            assert((mod.enemy_word.text == "BUNDESWEHR") == (side == 1))
        menu.play_pressed.emit(0)
        assert(mod.pending == side)
        if side == 0:
            menu._side_buttons[0].pressed.emit()
            menu.play_pressed.emit(0)
            assert(menu._side_marks[0].on and not mod.selected and mod.pending == -1)
    menu._side_page.hide()
    mod._update_menu(menu)
    menu._single_page.show()
    mod._update_menu(menu)
    assert(not mod.enemy_bw)

    # A direct host restores the saved mask. A client cannot select either side.
    menu._single_page.hide()
    menu._side_page.show()
    menu.faction_idx = 0
    menu._net_role = true
    menu.host = true
    mod.mp = {"net": menu, "direct": 3}
    mod._update_menu(menu)
    assert(mod.selected and mod.enemy_bw)
    menu._side_page.hide()
    mod._update_menu(menu)
    mod.mp.direct = 2
    menu._side_page.show()
    mod._update_menu(menu)
    assert(not mod.selected and mod.enemy_bw)
    menu.host = false
    mod._update_menu(menu)
    assert(not mod.side_row.visible and not mod.enemy_bw)
    mod._remove_menu()
    mod.free()
    menu.free()

class ProfileProvider extends Node:
    var PROFILES = []
    func accepts_factions():return 1

class ProfilePicker extends Node:
    var _open = false
    var _menu

class DutchSide extends Node:
    var choice = "Nobody"
    var side = self
    var wire = self
    var _agreed = []
    func role():return choice

func check_profile_selection():
    var loader = Loader.new()
    var menu = SkirmishMenu.new()
    root.add_child(menu)
    loader.game = menu
    var mod = faction_script().new()
    root.add_child(mod)
    var provider = ProfileProvider.new()
    var picker = ProfilePicker.new()
    picker.name = "Selector"
    picker._menu = menu
    provider.add_child(picker)
    root.add_child(provider)
    loader.mods = {"project_bundeswehr":{"instance":mod}, "defilade_faction_profiles":{"instance":provider}}
    mod._mod_init(loader)
    mod.session_script = MatchSession
    assert(mod in get_nodes_in_group(&"defilade_factions"))
    assert(mod.faction.name == "Bundeswehr" and mod.faction.roster == 0)
    assert(not mod.faction.tables["roster.gd"].has("FIELD"))
    var flag = Image.load_from_file(mod.mod_dir.path_join(mod.faction.tables["preview.gd"].SHOW.flag))
    assert(flag != null and not flag.is_empty())
    mod._mode(true)
    mod._update_menu(menu)
    assert(mod.side_row.visible)
    mod.option.pressed.emit()
    picker._open = true
    mod._update_menu(menu)
    assert(mod.selected and mod.side_row.visible) # profile not adopted yet
    provider.PROFILES = [mod.faction.merged({"mod":"project_bundeswehr"})]
    mod._update_menu(menu)
    assert(not mod.selected and not mod.side_row.visible)
    menu.enemy.pressed.emit()
    menu.play_pressed.emit(0)
    assert(menu.enemy_idx == 1 and not mod.enemy_bw and mod.pending == -1)
    picker._open = false
    mod._update_menu(menu)
    assert(mod.side_row.visible)
    var nld = DutchSide.new()
    loader.mods["nld_army"] = {"instance":nld}
    root.add_child(nld)
    var dutch = VBoxContainer.new()
    dutch.name = "NldChoice"
    menu._side_page.add_child(dutch)
    menu._side_page.move_child(dutch, 3)
    mod._update_menu(menu)
    assert(dutch.get_index()==3 and mod.side_row.get_index()==4)
    menu.enemy_idx = 0
    mod._update_menu(menu)
    menu.enemy.pressed.emit()
    assert(mod.enemy_bw)
    nld.choice = "The enemy"
    mod._update_menu(menu)
    assert(not mod.enemy_bw)
    nld.choice = "Nobody"
    picker._open = true
    mod._update_menu(menu)
    var bridge = load(mod.mod_dir.path_join(mod.faction.layers[0][0]))
    loader.playing = true
    for sides in [[0], [1], [0,1], []]:
        menu.cfg = {"factions":[0,0],"mode":1,"infantry":false}
        var layer = bridge.new()
        provider.add_child(layer)
        layer.setup(loader, {0:"Bundeswehr" if 0 in sides else "NATO", 1:"Bundeswehr" if 1 in sides else "NATO"})
        menu.supply = false
        mod._process(0.0)
        assert(not mod.active)
        menu.supply = true
        mod._process(0.0)
        layer.cleanup()
        layer.free()
        if sides.is_empty():assert(not mod.active)
        else:assert(mod.active.sides == sides)
        mod._stop()
    nld.choice = "Me"
    for player in [0,1]:
        menu.player_team = player
        var both = bridge.new()
        provider.add_child(both)
        both.setup(loader, {0:"Bundeswehr",1:"Bundeswehr"})
        mod._process(0.0)
        assert(mod.active.sides == [1-player])
        mod._stop()
        both.free()
    loader.mods.erase("nld_army")
    nld.free()
    var layer = bridge.new()
    provider.add_child(layer)
    loader.online = true
    layer.setup(loader, {0:"Bundeswehr"})
    assert(not mod.selector_layer)
    loader.online = false
    layer.setup(loader, {0:"Bundeswehr"})
    layer.cleanup()
    mod._process(0.0)
    assert(not mod.active)
    mod._mod_unload()
    assert(not mod.is_in_group(&"defilade_factions"))
    provider.free()
    mod.free()
    menu.free()

class TabStub extends Control:
    var side = 0
    var ui
    func _spans():return [Vector2(0,60),Vector2(90,60),Vector2(180,70),Vector2(280,40)]
    func _at(point):return 3 if point.x<320 else -1

class SandboxPicker extends Control:
    var _tabs = []
    var _cards = [[],[]]
    var battle = {"factions":[0,0]}
    var picked = [true,true]
    func pick(side, index):
        assert(index==0)
        picked[side] = false
    func swap(_t,_a,_b):pass

static func sandbox_script():
    var source = FileAccess.get_file_as_string("res://../project_bundeswehr/sandbox.gd")
    var script = GDScript.new()
    script.source_code = source.replace("extends RefCounted", """
extends RefCounted
class Faction:
    enum Kind {BLUE}
    static var ROSTER = [[]]
class AutoBattlerPage:
    class _FactionTabs extends Control:
        var page
        var side
        func _draw():pass
class AutoBattle:
    var factions = [0,0]
class CommandLayer:
    enum Tool {RIFLEMAN,BRADLEY,GRAD,ROCKET}
class Vehicle:
    enum Kind {GRAD}
class Army:
    static func hull_index(_kind):return -1
""")
    assert(script.reload()==OK)
    return script

func check_sandbox_tabs():
    var sandbox = sandbox_script().new()
    var page = SandboxPicker.new()
    root.add_child(page)
    sandbox.picker = page
    sandbox.adapter = page
    sandbox.cloth = true
    sandbox.battle = page.battle
    # The Dutch row is added after the native tabs and hides them.
    for side in [0,1]:
        var tab = TabStub.new()
        tab.side = side
        page.add_child(tab)
        page._tabs.append(tab)
        sandbox._layout(tab)
        tab.hide()
        var row = TabStub.new()
        row.ui = page
        row.name = "NldRow%d" % side
        row.side = side
        row.size = Vector2(520,40)
        page.add_child(row)
        sandbox._layout(tab)
        var button = sandbox.tabs[tab].bw
        assert(button.is_visible_in_tree() and button.get_parent()==row and button.position.x>320)
        button.pressed.emit()
        assert(sandbox.chosen==[side] and not page.picked[side])
        var click = InputEventMouseButton.new()
        click.pressed = true
        click.button_index = MOUSE_BUTTON_LEFT
        click.position = Vector2(290,10)
        row.gui_input.emit(click)
        assert(sandbox.chosen.is_empty())
        row.free()
        tab.show()
        sandbox._layout(tab)
        assert(sandbox.tabs[tab].bw.is_visible_in_tree())
    for tab in page._tabs:sandbox._detach(tab)
    assert(sandbox.tabs.is_empty())
    page.free()

class Lobby extends VBoxContainer:
    signal rebuilt
    var _lobby_page = self
    var lobby = self
    var _match_rows = self
    var _body = self
    var factions = [0, 0]
    var direction = 1
    var mask = 0
    var joined := true
    var mine := true
    func in_lobby(): return joined
    func i_am_owner(): return mine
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
    var dutch = DutchSide.new()
    mp.api = Loader.new()
    mp.api.mods["nld_army"] = {"instance":dutch}
    lobby.mask = 3
    for mine in [true,false]:
        lobby.mine = mine
        for reserved in [[],[0],[1],[0,1]]:
            dutch._agreed = reserved
            mp._refresh_rows()
            for side in [0,1]:
                var button = lobby.get_child(side)
                assert((button.get_child(0).text=="BUNDESWEHR") == (side not in reserved))
                assert(bool(mp._lobby_mask() & (1<<side)) == (side not in reserved))
    lobby.mine = true
    lobby.direction = 1
    dutch._agreed = [0]
    mp._refresh_rows()
    lobby.get_child(0).pressed.emit()
    assert(lobby.factions==[1,0] and lobby.mask==2 and mp.room_mask==2)
    assert(dutch._agreed==[0])
    mp._clear_rows()
    dutch.free()
    lobby.free()

class LobbyMatch extends Node:
    var net_game = self
    var tester_menu
    var cfg = {"mode":1, "infantry":false, "factions":[0,0]}
    var command = true
    var supply = true
    var match_over = false

class MatchSession extends Node:
    var sides
    var wiesel
    func start(_api, _game, _team, selected):
        sides = selected
        return true
    func tick(_delta): pass
    func stop(): queue_free()

func check_lobby_rematch():
    var mod = faction_script().new()
    var api = Loader.new()
    var lobby = Lobby.new()
    var parent = LobbyMatch.new()
    var net = TestNetGame.new()
    net.name = "NetSession"
    parent.add_child(net)
    root.add_child(lobby)
    parent.tester_menu = lobby
    api.game = parent
    mod.api = api
    mod.session_script = MatchSession
    mod.mp = multiplayer_script(false).new()
    mod.mp.api = api
    mod.mp.version = "test"
    lobby.mask = 1
    mod._process(0)
    # The owner's window joins the split server as a client first.
    net.client = true
    api.online = true
    api.playing = true
    net.match_offered.emit({mod.mp.KEY:1, mod.mp.VERSION_KEY:"test"})
    mod._process(0)
    assert(mod.mp_active and mod.active.sides==[0])
    net.match_ended.emit("end")
    net.closed.emit("return")
    net.client = false
    api.playing = false
    api.online = false
    mod._process(0)
    assert(not mod.active and mod.mp.offered==0)
    # The same lobby now hosts in-process. SE still sees the old loopback.
    net.host = true
    for mask in [1,0,2,3]:
        lobby.mask = mask
        mod._process(0)
        api.playing = true
        mod._process(0)
        mod._process(0)
        assert(mod.mp_active==(mask!=0))
        if mask:assert(mod.active.sides==[[],[0],[1],[0,1]][mask])
        api.playing = false
        mod._process(0)
        assert(not mod.active)
    # A cached lobby choice alone must never activate a solo session or guest.
    api.playing = true
    lobby.mine = false
    mod._process(0)
    assert(not mod.active)
    lobby.mine = true
    net.host = false
    mod._process(0)
    assert(not mod.active)
    net.host = true
    lobby.joined = false
    mod._process(0)
    assert(not mod.active)
    mod._stop_runtime()
    mod.free()
    parent.free()
    lobby.free()

func check_ai_orders():
    # Capture what the real faction filter forwards to Defilade's commander.
    var path = ProjectSettings.globalize_path("res://../project_bundeswehr/catalog.gd")
    var source = FileAccess.get_file_as_string(path)
    var start = source.find("class Procurement extends RtsCommander:")
    var end = source.find("\nstatic func overrides(", start)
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
        commander.bw = {"sides":[side], "ai":[7], "custom_commander":false, "native_tools":[7,8]}
        commander.orders.clear()
        assert(commander._order_unit(side, 2, 7, 0.5, barracks))
        assert(commander._order_unit(side, 2, 7, 1.0))
        assert(not commander._order_unit(side, 2, 8, 0.0, barracks))
        assert(commander._order_unit(1-side, 2, 8, 0.0, barracks))
        assert(commander.orders == [[side, 2, 7, 0.5, barracks], [side, 2, 7, 1.0, null],
            [1-side, 2, 8, 0.0, barracks]])
        # A foreign tool still goes to its own commander with the selected building.
        commander.bw.custom_commander = true
        assert(not commander._order_unit(side, 2, 8, 0.0, barracks))
        assert(commander._order_unit(side, 2, 9, 0.5, barracks))
        assert(commander.orders.back()==[side, 2, 9, 0.5, barracks])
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
    check_script_conflicts()
    check_catalog_install()
    check_fingerprint_chain(multiplayer_script(false).new())
    check_skirmish_selection()
    check_profile_selection()
    check_sandbox_tabs()
    check_lobby_arrows()
    check_lobby_rematch()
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

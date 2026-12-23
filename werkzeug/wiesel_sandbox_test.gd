# DefiladeSE probe for a separate, headless install with isolated APPDATA.
extends Node
var api

func _mod_init(service):
    if DisplayServer.get_name() == "headless" and ("--bw-sandbox-test" in OS.get_cmdline_user_args() or "--bw-save-test" in OS.get_cmdline_user_args()):
        api = service
        process_mode = Node.PROCESS_MODE_ALWAYS
        check.call_deferred()

func check():
    var tree = get_tree()
    tree.create_timer(215).timeout.connect(tree.quit.bind(2))
    var root = api.get_se().get_node("Mod_bundeswehr")
    var units = root.get_node("Mod_bundeswehr_units")
    var game = api.get_game()
    game.tester_menu.open_auto()
    await tree.create_timer(0.6).timeout
    var picker = units.sandbox.picker
    for side in 2:
        picker.set_faction(side,Faction.Kind.BLUE)
        picker._on_clear(side)
    await tree.create_timer(0.6).timeout
    for side in 2:
        var pair = units.sandbox.pairs[side]
        var mk = pair.tiles.bw_wiesel_mk20
        var tow = pair.tiles.bw_wiesel_tow
        if not mk.is_visible_in_tree() or not mk._pic.tex or not tow.is_visible_in_tree() or not tow._pic.tex:
            return
        if mk.get_global_rect().intersects(tow.get_global_rect()) or mk.tex == tow.tex:
            return
        var click = InputEventMouseButton.new()
        click.pressed = true
        click.button_index = MOUSE_BUTTON_LEFT
        for i in 2-side:
            mk._gui_input(click)
        tow._gui_input(click)
        tow._gui_input(click)
        click.button_index = MOUSE_BUTTON_RIGHT
        tow._gui_input(click)
        click.button_index = MOUSE_BUTTON_LEFT
        for i in 1+side:
            pair.anchor._gui_input(click)
        if picker.battle.hulls(side) != 4 or pair.battle.count(side,mk.card) != 2-side or pair.battle.count(side,tow.card) != 1:
            return
    picker._start(false)
    while not game.sandbox or not api.is_in_match():
        await tree.create_timer(0.4).timeout
    await tree.create_timer(1).timeout
    game.sandbox.auto_place()
    game.sandbox.start()
    # Exercise a scan in the spawn frame, before deferred vehicle fitting.
    root.get_node("Mod_bundeswehr_marder_test")._scan()
    await tree.create_timer(1.5).timeout
    var wiesel = [0,0]
    var marder = [0,0]
    var tow_counts = [0,0]
    for v in game.vehicles:
        if v.label() == "Wiesel 1 MK20" and v.max_hp() == 65 and not v.bay:
            wiesel[v.team] += 1
        elif v.label() == "Marder 1A3" and v.bay:
            marder[v.team] += 1
        elif v.label() == "Wiesel 1 TOW" and v.hull_ammo.tows == 4 and not v.bay:
            tow_counts[v.team] += 1
    var ok = wiesel == [2,1] and marder == [1,2] and tow_counts == [1,1]
    print("SANDBOX ",ok," Wiesel ",wiesel," Marder ",marder," TOW ",tow_counts)
    if ok and "--bw-save-test" in OS.get_cmdline_user_args():
        ok = await round_trip(game)
    elif ok:
        ok = await check_launcher(game)
    root._mod_unload()
    await tree.process_frame
    tree.quit(0 if ok else 1)

# Let the original AI acquire a stationary armoured target. Move the
# target to a clear lane because sandbox terrain is generated per match.
func check_launcher(game):
    var shooter
    var target
    for v in game.vehicles:
        if v.label() == "Wiesel 1 TOW":
            if v.team == 0:
                shooter = v
            else:
                target = v
    for v in game.vehicles:
        if v != shooter:
            v.set_physics_process(false)
    var tree = get_tree()
    tree.paused = false
    var clear = false
    for i in 16:
        var direction = -shooter.global_basis.z.rotated(Vector3.UP,i*TAU/16)
        target.global_position = shooter.global_position + direction*42
        await tree.physics_frame
        if shooter._ifv_hull_ok(target,shooter._tow_point(),shooter.hull_reach(),Vehicle.TOW_MIN_RANGE):
            clear = true
            break
    if not clear:
        print("No clear lane for TOW test")
        return false
    # The game pauses automatically just after deployment.
    for i in 40:
        tree.paused = false
        await tree.create_timer(.25).timeout
        if shooter.tows_fired: break
    tree.paused = false
    await tree.create_timer(2).timeout
    print("TOW_RESULT ",shooter.tows_fired," remaining ",shooter.hull_ammo.tows,
        " cannon ",shooter._mg_rounds," target HP ",target.hp," paused ",tree.paused)
    return shooter.tows_fired == 1 and shooter.hull_ammo.tows == 3 and shooter._mg_rounds == 0

func round_trip(game):
    var tree = get_tree()
    var saves = load("res://scripts/core/save_game.gd")
    var store = load("res://scripts/core/save_store.gd")
    var slot = store.new_slot_id()
    var before = game.vehicles[0].get_instance_id()
    tree.paused = true
    # A re-created Wiesel must keep its saved damage and ammunition.
    var graph = load("res://scripts/core/save_graph.gd")
    for v in game.vehicles:
        if v.label() == "Wiesel 1 MK20":
            v.hp = 41.0
            v.hull_ammo.stow = 123
        elif v.label() == "Wiesel 1 TOW":
            v.hp = 47.0
            v.hull_ammo.tows = 2
        if graph.key_of(v.get_script()) != graph.key_of(Vehicle):
            print("SAVE_UNREGISTERED ", v.label(), " ", graph.key_of(v.get_script()))
            return false
    if not saves.can_save(game):
        print("SAVE_UNAVAILABLE")
        return false
    var result = await saves.save_now(game,slot,"Bundeswehr sandbox probe")
    if not result.get("ok",false):
        print("SAVE_FAILED ",result)
        return false
    print("SAVE_WRITTEN ",result.gen)
    var error = await saves.load_game(game,slot,result.gen)
    if error:
        print("LOAD_FAILED ",error)
        return false
    # The request starts an asynchronous rebuild. Never count the original world.
    for i in 180:
        await tree.create_timer(0.5,true,false,true).timeout
        if is_instance_id_valid(before) or not api.is_in_match():
            continue
        var wiesel = [0,0]
        var marder = [0,0]
        var tow_counts = [0,0]
        for v in game.vehicles:
            var id = v.get_meta(&"bw_unit_id","")
            if (id == "bw_wiesel_mk20" and v.label() == "Wiesel 1 MK20" and not v.bay
                    and v.hp == 41.0 and v.hull_ammo and v.hull_ammo.stow == 123):
                wiesel[v.team] += 1
            elif v.label() == "Marder 1A3" and v.bay:
                marder[v.team] += 1
            elif (id == "bw_wiesel_tow" and v.label() == "Wiesel 1 TOW" and not v.bay
                    and v.hp == 47.0 and v.hull_ammo and v.hull_ammo.tows == 2):
                tow_counts[v.team] += 1
        if wiesel == [2,1] and marder == [1,2] and tow_counts == [1,1]:
            print("SAVE_ROUNDTRIP_OK")
            return true
    print("LOAD_INCOMPLETE")
    for v in game.vehicles:
        print("LOADED_HULL ", v.label(), " ", v.get_meta(&"bw_unit_id",""), " ", v.hp,
            " bay=", is_instance_valid(v.bay), " ammo=", [v.hull_ammo.stow,v.hull_ammo.tows] if v.hull_ammo else [])
    return false

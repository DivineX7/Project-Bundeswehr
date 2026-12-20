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
        if not pair.tile.is_visible_in_tree() or not pair.tile._pic.tex:
            return
        var click = InputEventMouseButton.new()
        click.pressed = true
        click.button_index = MOUSE_BUTTON_LEFT
        for i in 2-side:
            pair.tile._gui_input(click)
        for i in 1+side:
            pair.anchor._gui_input(click)
        if picker.battle.hulls(side) != 3 or pair.battle.extra != 2-side:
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
    for v in game.vehicles:
        if v.label() == "Wiesel 1 MK20" and v.max_hp() == 65 and not v.bay:
            wiesel[v.team] += 1
        elif v.label() == "Marder 1A3" and v.bay:
            marder[v.team] += 1
    var ok = wiesel == [2,1] and marder == [1,2]
    print("SANDBOX ",ok," Wiesel ",wiesel," Marder ",marder)
    if ok and "--bw-save-test" in OS.get_cmdline_user_args():
        ok = await round_trip(game)
    root._mod_unload()
    await tree.process_frame
    tree.quit(0 if ok else 1)

func round_trip(game):
    var tree = get_tree()
    var saves = load("res://scripts/core/save_game.gd")
    var store = load("res://scripts/core/save_store.gd")
    var slot = store.new_slot_id()
    var before = game.vehicles[0].get_instance_id()
    tree.paused = true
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
        for v in game.vehicles:
            if v.get_meta(&"bw_unit_id","") == "bw_wiesel_mk20" and v.label() == "Wiesel 1 MK20" and not v.bay:
                wiesel[v.team] += 1
            elif v.label() == "Marder 1A3" and v.bay:
                marder[v.team] += 1
        if wiesel == [2,1] and marder == [1,2]:
            print("SAVE_ROUNDTRIP_OK")
            return true
    print("LOAD_INCOMPLETE")
    return false

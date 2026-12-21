# DefiladeSE probe for a separate, headless install with isolated APPDATA.
extends Node
var api

func _mod_init(service):
    if DisplayServer.get_name() == "headless" and "--bw-check" in OS.get_cmdline_user_args():
        api = service
        process_mode = Node.PROCESS_MODE_ALWAYS
        check.call_deferred()

func check_troops(sandbox, row, active, expected=10):
    var pictures = {}
    for c in row:
        if c.card.get("vehicle",true):continue
        var r = sandbox.edited.get(c)
        if active:
            if not r or not r.art or r.art==r.tex or c.tex!=r.art or c._pic.tex!=r.art:return false
            if c.card.tool!=sandbox.RIFLE and (c.card.name!=r.base.name or c.tooltip_text!=r.tooltip):return false
        elif r or c.tex!=c._pic.tex:
            return false
        pictures[c.tex] = true
    print("SANDBOX infantry cards=",pictures.size()," Flecktarn=",active)
    return pictures.size()==expected

func check():
    var tree = get_tree()
    tree.create_timer(215).timeout.connect(tree.quit.bind(2))
    var root = api.get_se().get_node("Mod_bw_fraktion")
    var units = root.sandbox.wiesel
    var game = api.get_game()
    game.tester_menu.open_auto()
    await tree.create_timer(0.6).timeout
    var picker = root.sandbox.picker
    for side in 2:
        picker.set_faction(side,Faction.Kind.BLUE)
        picker._on_clear(side)
        root.sandbox._choose(side)
    await tree.create_timer(0.6).timeout
    root.sandbox._west(0)
    if not check_troops(root.sandbox,picker._cards[0],false) or not check_troops(root.sandbox,picker._cards[1],true):
        tree.quit(1)
        return
    root.sandbox._choose(0)
    await tree.create_timer(0.6).timeout
    for side in 2:
        if not check_troops(root.sandbox,picker._cards[side],true):
            tree.quit(1)
            return
        var pair = units.pairs[side]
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
    print("SPLIT ",units.counts())
    picker._start(false)
    while not game.sandbox or not api.is_in_match():
        await tree.create_timer(0.4).timeout
    await tree.create_timer(1).timeout
    var tray = game.sandbox._tray
    # Deployment also offers whole squads alongside individual troops.
    if not is_instance_valid(tray) or not check_troops(root.sandbox,tray._cards,true,22):
        tree.quit(1)
        return
    game.sandbox.auto_place()
    game.sandbox.start()
    # Exercise a scan in the spawn frame, before deferred vehicle fitting.
    root.active._scan()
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
    print("PLAN ",root.sandbox.counts)
    var ok = wiesel == [2,1] and marder == [1,2] and tow_counts == [1,1]
    print("SANDBOX ",ok," Wiesel ",wiesel," Marder ",marder," TOW ",tow_counts)
    tree.quit(0 if ok else 1)

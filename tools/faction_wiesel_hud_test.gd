# Run in a headless DefiladeSE copy with only bw_fraktion and this probe.
extends Node

const FRAMES = 36
const TOW_COUNTS = [4, 3, 2, 1, 0, 1, 2, 3, 4]
var game
var bw
var se
var selected
var refreshes := 0

func _mod_init(api):
    if DisplayServer.get_name() != "headless" or not "--bw-check" in OS.get_cmdline_user_args():
        return
    process_mode = Node.PROCESS_MODE_ALWAYS
    process_priority = 1800 # Rebuild after the faction (1100), before rendering.
    game = api.get_game()
    se = api.get_se()
    bw = se.get_node("Mod_bw_fraktion")
    get_tree().create_timer(160.0, true, false, true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred()

func _process(_delta):
    if not is_instance_valid(selected):
        return
    var d = game.command._dossier
    # Headless hides the HUD. Use the actual selection and the native refresh,
    # including updates that occur after the faction has already processed.
    d._gather()
    if d._hulls != [selected]:return
    if d.has_method("show"):
        d.show()
    d._hull_card.show()
    d._refresh_hull()
    if d._hull_card.vm.get("id") == selected.get_instance_id():
        refreshes += 1

func spawn_bradley(team=0, at=Vector3.ZERO):
    var v = Vehicle.new()
    v.process_mode = Node.PROCESS_MODE_DISABLED
    game.add_child(v)
    v.setup(game, Vehicle.Kind.BRADLEY, team, at, Vector3.FORWARD)
    game.vehicles.append(v)
    return v

func check_tow(v):
    var ammo = v.hull_ammo
    if v._mg_belt or ammo.stow or ammo.stow_max or ammo.refill(30) or not ammo.full():return false
    var target = v.global_position + Vector3.FORWARD * 95.0
    var rounds = v._mg_rounds
    v._mg_left = 1
    v._ifv_fire(target)
    v._mg_fire()
    if v._mg_rounds != rounds or v._mg_left or v._mg_belt:return false
    var missiles = v.tows_fired
    v._fire_tow(target)
    print("TOW fired ", v.tows_fired - missiles, " cannon ", v._mg_rounds - rounds, " remaining ", ammo.tows)
    return v.tows_fired == missiles + 1 and ammo.tows == 3 and v._mg_rounds == rounds and v.tow_reload_seconds() == 45

func position_tow_target(v, enemy):
    # A building can block the original target. NO LINE correctly takes
    # precedence over the reload countdown, so find an open firing lane first.
    for distance in [95.0, 42.0]:
        for i in 16:
            var direction = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16)
            enemy.global_position = v.global_position + direction * distance
            await get_tree().physics_frame
            if not v._ifv_hull_ok(enemy, v._tow_point(), v.hull_reach(), Vehicle.TOW_MIN_RANGE):
                continue
            # Physics is disabled on these hulls. Run the native attack update
            # so the order has a firing solution before reading its status.
            v.attack(enemy)
            v._tick_attack(0.3)
            if v.attack_hull == enemy and v.attack_shot:
                return true
    print("No clear firing lane for Wiesel TOW status check")
    return false

func check_tow_status(cmd, v):
    # Give the native order feedback a real enemy target, then let the
    # faction tick correct the world label and the selected card together.
    var enemy = spawn_bradley(1, Vector3.FORWARD * 95.0)
    var id = v.get_instance_id()
    var ok = await position_tow_target(v, enemy)
    await get_tree().process_frame
    for state in [[3,12.5,"RELOADING 13 s","TOW  13 s"], [1,0.01,"RELOADING 1 s","TOW  1 s"],
            [1,0.0,"","TOW"], [0,45.0,"OUT OF AMMO","TOW"], [4,0.0,"","TOW"]]:
        v.hull_ammo.tows = state[0]
        v._tow_t = state[1]
        UnitWord.tick(cmd, 0.3)
        await get_tree().process_frame
        var mark = UnitWord.marks.get(id)
        var word = mark[1] if mark else ""
        var row = cmd._dossier._hull_card.vm.arms[0]
        if word != state[2] or row.word != state[3] or row.n != state[0] or row.max != 4 or v._tow_t != state[1]:
            print("Wrong TOW status ", state, " got ", word, " ", row)
            ok = false
    v.clear_attack()
    UnitWord.tick(cmd, 0.3)
    game.vehicles.erase(enemy)
    enemy.queue_free()
    return ok

func check_markers(cmd, pairs):
    var hud = cmd._unit_marks
    var silhouettes = bw.active.wiesel.marks
    for scale in [1.0, 1.5]:
        hud._refresh(true)
        hud._sync()
        hud._bake(scale)
        var painter = hud._vp.get_child(0)
        var rects = []
        for id in pairs:
            var fig = &"bradley" if id == "marder" else StringName(id)
            for v in pairs[id]:
                var entry = hud.entry_of(v)
                if entry.get("fig") != fig or hud._nodes[entry.id].e.fig != fig:
                    print("Wrong vehicle marker ", id, " ", entry)
                    return false
            var key = UnitMarks.fig_key(Faction.Kind.BLUE, fig, Vehicle.Kind.BRADLEY)
            var texture = UnitFigures.texture(Faction.Kind.BLUE, fig, Vehicle.Kind.BRADLEY)
            if not texture or not painter.cells.has(key) or not painter.figs.has(key):return false
            if id == "marder":
                if texture in silhouettes.values():return false
            elif texture != silhouettes[id]:return false
            var rect = painter.cells[key]
            if not Rect2(Vector2.ZERO,hud._vp.size).encloses(rect):return false
            for other in rects:
                if rect.intersects(other):return false
            rects.append(rect)
        print("Wiesel and Marder markers ",scale," ",rects)
    return true

func check_selection(cmd, pairs):
    pairs["marder"] = [spawn_bradley(), spawn_bradley()]
    for marder in pairs.marder:
        bw.active._fit(marder)
        if not marder.crates or marder.crates.stock != 4:return false
    if not check_markers(cmd, pairs):
        print("Wiesel marker check failed")
        return false
    var marks = cmd._unit_marks
    marks._refresh(true)
    marks._sync()
    # Headless has no on-screen markers. Expose just these six candidates
    # and exercise the real double-click path for each vehicle type.
    for node in marks._nodes.values():node.on_screen = false
    for pair in pairs.values():
        for v in pair:
            var entry = marks.entry_of(v)
            if entry.is_empty() or not marks._nodes.has(entry.id):return false
            marks._nodes[entry.id].on_screen = true
    for pair in pairs.values():
        if not cmd._pick_kind(marks.entry_of(pair[0]), false):
            print("No group selected for ", pair[0].label())
            return false
        print("Double-click ", pair[0].label(), " -> ", cmd.selected_vehicles.map(func(v):return v.label()))
        if cmd.selected_vehicles.size() != pair.size():return false
        for v in pair:
            if v not in cmd.selected_vehicles:return false
    var mk = pairs.bw_wiesel_mk20
    marks._nodes[marks.entry_of(mk[1]).id].on_screen = false
    # A single visible vehicle does not require a group selection.
    var visible = marks.same_kind(marks.entry_of(mk[0]))
    if visible.size() != 1 or visible[0].hull != mk[0]:return false
    var mixed = [mk[0], pairs.bw_wiesel_tow[0], pairs.marder[0]]
    cmd.select_units([], mixed, false)
    print("Manual selection ", cmd.selected_vehicles.map(func(v):return v.label()))
    return cmd.selected_vehicles.size() == 3 and mixed.all(func(v):return v in cmd.selected_vehicles)

func check_reload(cmd, v):
    se.unload_mod("bw_fraktion")
    await get_tree().process_frame
    for id in ["bw_wiesel_mk20","bw_wiesel_tow"]:
        if UnitFigures._tex.has("%d|%s|%d" % [Faction.Kind.BLUE,id,Vehicle.Kind.BRADLEY]):return false
    se._load_single_mod(se.mods.bw_fraktion)
    await get_tree().process_frame
    cmd._unit_marks._refresh(true)
    if cmd._unit_marks.entry_of(v).get("fig") != &"bw_wiesel_tow":return false
    var d = cmd._dossier
    cmd.select_units([], [v], false)
    d._gather()
    d._refresh_hull()
    var vm = d._hull_card.vm
    print("Reloaded card ", vm.get("name"), " ", vm.get("arms"))
    return vm.get("name") == "Wiesel 1 TOW" and vm.arms.size() == 1 and vm.arms[0].word == "TOW" and vm.arms[0].n == v.hull_ammo.tows

func check():
    var cfg = MatchConfig.new()
    cfg.mode = MatchConfig.Mode.RTS
    cfg.factions[0] = Faction.Kind.BLUE
    cfg.rts_supply = 5000
    cfg.rts_enemy_general = false
    bw.pending = 0
    game._start_match(cfg)
    while not bw.active or not is_instance_valid(game.command) or not game.command._dossier:
        await get_tree().create_timer(0.25).timeout
    var cmd = game.command
    var card = cmd._dossier._hull_card
    var ok = true
    var pairs = {}
    for id in ["bw_wiesel_mk20", "bw_wiesel_tow"]:
        # Keep the TOW launcher clear of the two MK20 hulls at the origin.
        var v = spawn_bradley(0, Vector3.RIGHT * 16.0 if id == "bw_wiesel_tow" else Vector3.ZERO)
        var crates = v.crates
        if not bw.active.wiesel.registry.configure(id, v):
            get_tree().quit(1)
            return
        var tow = id == "bw_wiesel_tow"
        if not crates or not crates.is_queued_for_deletion() or v.crates or not v.hull_ammo:
            print("Wrong supply configuration for ", id)
            get_tree().quit(1)
            return
        if not tow and (v._mg_belt + v.hull_ammo.stow != 400 or v.hull_ammo.tows_max != 0):
            get_tree().quit(1)
            return
        if tow and (v.hull_ammo.tows != 4 or v.hull_ammo.tows_max != 4):
            get_tree().quit(1)
            return
        cmd.select_units([], [v], false)
        selected = v
        # Resume at a frame boundary so every sample follows a complete tick.
        await get_tree().process_frame
        refreshes = 0
        var height = 0.0
        var failures = 0
        for frame in FRAMES:
            var count = TOW_COUNTS[frame % TOW_COUNTS.size()]
            if tow:
                # Simulate expenditure and resupply on the same selected hull.
                v.hull_ammo.tows = count
            await get_tree().process_frame
            var arms = card.vm.get("arms", [])
            if frame == 0:
                height = card.size.y
            var stable = card.is_visible_in_tree() and height > 0 and card.size.y == height
            var title = "Wiesel 1 TOW" if tow else "Wiesel 1 MK20"
            var correct = card.vm.get("name") == title and arms.size() == 1
            correct = correct and card.vm.get("photo") == bw.active.wiesel.icons[id]
            correct = correct and not "Experimental" in card.vm.get("notes", "")
            if correct and tow:
                correct = arms[0].word == "TOW" and arms[0].arm == 2 and arms[0].get("n") == count and arms[0].get("max") == 4
                correct = correct and v.hull_ammo.full() == (count == 4) and v.hull_ammo.dry() == (count == 0)
                correct = correct and is_equal_approx(v.hull_ammo.missing(), 0.1 * (4 - count))
            elif correct:
                correct = arms[0].arm == 1 and arms[0].word == "20 mm  %d + %d" % [v._mg_belt, v.hull_ammo.stow]
            if not stable or not correct or v.crates:
                if failures == 0:
                    print("Wrong card at frame ", frame, ": ", card.size, " ", card.vm.get("name"), " ", arms)
                failures += 1
        print("HUD ", id, " native=", refreshes, " height=", height, " failures=", failures)
        if refreshes != FRAMES or failures > 0 or is_instance_valid(crates):
            ok = false
        if tow and not check_tow(v):
            print("Wrong TOW armament")
            ok = false
        if tow and not await check_tow_status(cmd, v):
            ok = false
        var other = spawn_bradley()
        if not bw.active.wiesel.registry.configure(id, other):ok = false
        pairs[id] = [v, other]
    selected = null
    if not check_selection(cmd, pairs):
        print("Wiesel selection failed")
        ok = false
    if not await check_reload(cmd, pairs.bw_wiesel_tow[0]):
        print("Wiesel reload failed")
        ok = false
    if ok:
        print("WIESEL_FACTION_HUD_OK")
    get_tree().quit(0 if ok else 1)

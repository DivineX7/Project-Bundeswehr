# Run in a headless DefiladeSE copy with only bw_fraktion and this probe.
extends Node

const FRAMES = 36
const TOW_COUNTS = [4, 3, 2, 1, 0, 1, 2, 3, 4]
var game
var bw
var selected
var refreshes := 0

func _mod_init(api):
    if DisplayServer.get_name() != "headless" or not "--bw-check" in OS.get_cmdline_user_args():
        return
    process_mode = Node.PROCESS_MODE_ALWAYS
    process_priority = 1000 # After the command layer, before bw_fraktion (1100).
    game = api.get_game()
    bw = api.get_se().get_node("Mod_bw_fraktion")
    get_tree().create_timer(160.0, true, false, true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred()

func _process(_delta):
    if not is_instance_valid(selected):
        return
    var d = game.command._dossier
    # The headless command layer can hide the selection. Drive its real card
    # through the native Bradley refresh before the faction processes this frame.
    d._hulls.assign([selected])
    if d.has_method("show"):
        d.show()
    d._hull_card.show()
    d._refresh_hull()
    if d._hull_card.vm.get("arms", []).size() > 1:
        refreshes += 1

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
    for id in ["bw_wiesel_mk20", "bw_wiesel_tow"]:
        var v = Vehicle.new()
        v.process_mode = Node.PROCESS_MODE_DISABLED
        game.add_child(v)
        v.setup(game, Vehicle.Kind.BRADLEY, 0, Vector3.ZERO, Vector3.FORWARD)
        game.vehicles.append(v)
        if not bw.active.wiesel.registry.configure(id, v):
            get_tree().quit(1)
            return
        var tow = id == "bw_wiesel_tow"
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
            var correct = card.vm.get("name") == v.label() and arms.size() == 1
            if correct and tow:
                correct = arms[0].word == "TOW" and arms[0].arm == 2 and arms[0].get("n") == count and arms[0].get("max") == 4
            elif correct:
                correct = arms[0].arm == 1 and arms[0].word == "20 mm  %d + %d" % [v._mg_belt, v.hull_ammo.stow]
            if not stable or not correct:
                if failures == 0:
                    print("Wrong card at frame ", frame, ": ", card.size, " ", card.vm.get("name"), " ", arms)
                failures += 1
        print("HUD ", id, " native=", refreshes, " height=", height, " failures=", failures)
        if refreshes != FRAMES or failures > 0:
            ok = false
    selected = null
    if ok:
        print("WIESEL_FACTION_HUD_OK")
    get_tree().quit(0 if ok else 1)

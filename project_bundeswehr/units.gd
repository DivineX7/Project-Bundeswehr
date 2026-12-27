extends Node

# Use the installed models, animation and sound code without running the
# bundle's global vehicle, uniform, icon or pricing passes.
var api
var team := -1
var sides := []
var sandbox_mode := false
var networked := false

func owns(side: int) -> bool:
    return side in sides

var vehicle
var uniform
var data
var hud
var kits_by_id := {}
const INFANTRY_LABELS = {
    CommandLayer.Tool.SQ_RIFLES:"SCHÜTZENGRUPPE",
    CommandLayer.Tool.SQ_SF:"FALLSCHIRMJÄGER",
}
var renamed_cards := {}
var infantry_notes := {}
var next_scan := 0.0
var wiesel
var guard
var barracks_cards := {}
var barracks_hud
var sandbox_groups
var jaeger
var fleet
var portraits
var catalog
var profiles
var game
var cfg
var original_names := {}
var selection_marks
var vehicle_dossier
var direct_fire

# Native refreshes can also run after the faction tick, e.g. on an order.
class VehicleDossier extends Dossier:
    var wiesel
    var refresh_marder: Callable

    func _refresh_hull() -> void:
        super._refresh_hull()
        if is_instance_valid(wiesel):
            wiesel._refresh_dossier(command)
        if refresh_marder.is_valid():
            refresh_marder.call(command)

func _bind_dossier(panel):
    if is_instance_valid(vehicle_dossier) and vehicle_dossier == panel:return
    if is_instance_valid(vehicle_dossier) and vehicle_dossier.get_script() == VehicleDossier:
        data.swap(vehicle_dossier, Dossier, Dossier)
    vehicle_dossier = null
    if is_instance_valid(panel) and panel.get_script() == Dossier:
        data.swap(panel, Dossier, VehicleDossier)
        panel.wiesel = wiesel
        if hud:panel.refresh_marder = _refresh_marder_card
        vehicle_dossier = panel

# F9 reloads the mod without replaying the lobby offer. Existing Wiesel
# hulls keep their IDs. Reconnect only the readout, never the economy or net.
func recover_wiesel_cards(a,g):
    api=a
    game=g
    cfg=g.cfg
    data=api.load_script("marder.gd").new()
    wiesel=service("wiesel").load_script("main.gd").new()
    add_child(wiesel)
    if not wiesel.setup(self,true):return
    _bind_marks(g.command.get("_unit_marks"))
    _bind_dossier(g.command.get("_dossier"))
    wiesel._refresh_dossier(g.command)

# The two Wiesel variants and Marder share one Bradley kind. Give only the
# Wiesel entries their own figures in the roster and on the battlefield.
class VehicleMarks extends UnitMarks:
    var silhouettes := {}
    var squad_groups := []

    func bind_figures(textures, groups):
        silhouettes = textures
        squad_groups = groups
        for id in silhouettes:
            var key = "%d|%s|%d" % [Faction.Kind.BLUE,id,Vehicle.Kind.BRADLEY]
            UnitFigures._tex[key] = silhouettes[id]
        _baked_for = 0.0
        _refresh()

    func release_figures():
        squad_groups = []
        for id in silhouettes:
            var key = "%d|%s|%d" % [Faction.Kind.BLUE,id,Vehicle.Kind.BRADLEY]
            if UnitFigures._tex.get(key) == silhouettes[id]:
                UnitFigures._tex.erase(key)
        silhouettes = {}
        _baked_for = 0.0
        _refresh()

    func _refresh(world: bool = true) -> void:
        super._refresh(world)
        # UnitRoster spaces cards by figure and can rebuild before the faction
        # tick. Restore squad figures before anyone reads the refreshed list.
        for group in squad_groups:
            group.sync_marks(command)
        for rows in [ours, theirs]:
            for entry in rows:
                var hull = entry.get("hull")
                if not is_instance_valid(hull) or hull.kind != Vehicle.Kind.BRADLEY:continue
                var id = hull.get_meta(&"bw_unit_id", "")
                if silhouettes.has(id):
                    entry.fig = StringName(id)

    # The native atlas enumerates stock figures only. Append both silhouettes
    # alongside the Bradley using the same pixel height at each UI scale.
    func _bake(px: float) -> void:
        super._bake(px)
        if not is_instance_valid(_vp) or not _vp.get_child_count():return
        var painter = _vp.get_child(0)
        var stock = fig_key(Faction.Kind.BLUE,&"bradley",Vehicle.Kind.BRADLEY)
        if not painter.cells.has(stock):return
        var height = roundi(painter.cells[stock].size.y)
        for id in silhouettes:
            var key = fig_key(Faction.Kind.BLUE,StringName(id),Vehicle.Kind.BRADLEY)
            if painter.cells.has(key):continue
            var image = silhouettes[id].get_image()
            image.clear_mipmaps()
            var width = maxi(1,roundi(height*float(image.get_width())/image.get_height()))
            image.resize(width,height,Image.INTERPOLATE_LANCZOS)
            painter.lay(key,Vector2(width,height))
            painter.figs[key] = ImageTexture.create_from_image(image)
            _vp.size.y = maxi(_vp.size.y,ceili(painter.cells[key].end.y)+2)
        painter.queue_redraw()

    func same_kind(entry: Dictionary) -> Array:
        var matches = super.same_kind(entry)
        var hull = entry.get("hull")
        if not is_instance_valid(hull) or hull.kind != Vehicle.Kind.BRADLEY:
            return matches
        var id = hull.get_meta(&"bw_unit_id", "")
        return matches.filter(func(row):
            var other = row.get("hull")
            return is_instance_valid(other) and other.get_meta(&"bw_unit_id", "") == id)

func _bind_marks(marks):
    if is_instance_valid(selection_marks) and selection_marks == marks:return
    if is_instance_valid(selection_marks) and selection_marks.get_script() == VehicleMarks:
        selection_marks.release_figures()
        data.swap(selection_marks, UnitMarks, UnitMarks)
    selection_marks = null
    if is_instance_valid(marks) and marks.get_script() == UnitMarks:
        data.swap(marks, UnitMarks, VehicleMarks)
        selection_marks = marks
        marks.bind_figures(wiesel.marks, barracks_cards.values())

# TeamRoster.side_name reads the match display names. Keep the faction
# identifiers, player colours and names of other teams untouched.
func _team_names(restore: bool):
    if restore and original_names.is_empty():return
    var names=Game.TEAM_NAME.duplicate()
    for side in sides:
        if side<0 or side>=names.size():continue
        if restore:
            if original_names.has(side) and names[side]=="BUNDESWEHR":
                names[side]=original_names[side]
        else:
            original_names[side]=names[side]
            names[side]="BUNDESWEHR"
    Game.TEAM_NAME=names
    if restore:original_names.clear()
    if is_instance_valid(game) and is_instance_valid(game.net_game):
        var roster=game.net_game.get("_roster")
        if is_instance_valid(roster) and is_instance_valid(roster.get("_panel")):
            roster._panel.queue_redraw()

func service(folder):
    var path=api.mod_dir.path_join("components").path_join(folder)
    return api.get_script().new(api.get_se(),api.mod_id,path,api.manifest)

func start(a,g,side,selected: Array = []):
    sides=selected.duplicate() if not selected.is_empty() else [side]
    sandbox_mode=g.cfg.mode==MatchConfig.Mode.SANDBOX
    networked=get_parent().mp_active
    api=a
    team=side
    game=g
    cfg=g.cfg
    var armor=service("marder")
    var infantry=service("infantry")
    var model=armor.load_script("main.gd")
    var display=armor.load_script("display.gd")
    var balance=api.load_script("marder.gd")
    var clothes=infantry.load_script("main.gd")
    var kits=api.load_script("profiles.gd")
    var orders=api.load_script("catalog.gd")
    if not kits or not orders or not model or not display or not balance or not clothes:
        api.log_error("Bundeswehr faction files are missing.")
        return false
    profiles=kits.new()
    data=balance.new()
    data.profiles=profiles
    vehicle=model.new()
    uniform=clothes.new()
    for part in [vehicle,uniform]:
        add_child(part)
        part.set_process(false)
    uniform.api=infantry
    vehicle._api=armor
    vehicle._balance=data
    vehicle._wanted=true
    vehicle._drive_bus=data.effects_bus()
    vehicle._load_drive_audio(armor)
    vehicle._load_ramp_audio(armor)
    vehicle._load_shots(armor)
    vehicle._battle=game
    game.child_entered_tree.connect(vehicle._on_spawn)
    game.child_entered_tree.connect(_entered)
    hud=display.new()
    hud.game=g
    hud.tool_id=CommandLayer.Tool.BRADLEY
    hud.icon=armor.load_texture("Marder-Icon.png")
    var vehicles=api.load_script("fleet.gd")
    if not vehicles:return false
    fleet=vehicles.new()
    if not fleet.start(self):return false
    var carriers=service("wiesel").load_script("main.gd")
    if not carriers:return false
    wiesel=carriers.new()
    add_child(wiesel)
    if not wiesel.setup(self):
        api.log_error("Wiesel setup failed.")
        return false
    var fire_script=api.load_script("direct_fire.gd")
    if fire_script:
        direct_fire=fire_script.new()
        direct_fire.start(self)
    var gallery=api.load_script("portraits.gd")
    if not gallery:return false
    portraits=gallery.new()
    portraits.fleet=fleet
    portraits.marder=vehicle._rigs
    portraits.marder_icon=hud.icon
    if sandbox_mode or (networked and not MpSplit.child):
        _team_names(false)
        # Both deployment panels size their own labels from Game.TEAM_NAME.
        if sandbox_mode and is_instance_valid(g.sandbox):
            if is_instance_valid(g.sandbox._tray):
                g.sandbox._tray._layout()
                g.sandbox._tray.queue_redraw()
            if is_instance_valid(g.sandbox._bar):g.sandbox._bar.queue_redraw()
    var registry=infantry.load_script("squads.gd")
    var presentation=infantry.load_script("barracks_hud.gd")
    if not registry or not presentation:return false
    barracks_cards=registry.cards(api)
    if barracks_cards.is_empty():return false
    for group in barracks_cards.values():
        group.setup(self)
        if not group.mark or (not sandbox_mode and SquadCards.men_of_unit(group.slot)!=group.SIZE):return false
    guard=barracks_cards["bw_sicherung"]
    jaeger=barracks_cards["bw_jaegergruppe"]
    barracks_hud=presentation.new()
    barracks_hud.groups=barracks_cards
    if wiesel.link:
        var queue_sync=infantry.load_script("barracks_sync.gd")
        if not queue_sync:return false
        wiesel.link.PURCHASES.append_array(barracks_cards.keys())
        wiesel.link.barracks=queue_sync.new()
    if sandbox_mode:
        if not fleet.install_sandbox(g.sandbox):
            api.log_error("Sandbox deployment is unavailable.")
            return false
        if not wiesel.client():
            var root=get_parent()
            var plan=root.mp.sandbox_counts() if wiesel.link else root.sandbox.counts
            sandbox_groups=root.sandbox.infantry
            if sandbox_groups:sandbox_groups.install(self,plan.get("groups",{}))
        api.log_info("Sandbox · Bundeswehr active on sides %s." % str(sides))
        return true
    var overrides = orders.overrides(g)
    if not overrides.is_empty():
        var owner_mod = get_parent()
        if not owner_mod.catalog_bridge:
            var bridge = api.load_script("script_conflicts.gd")
            if not bridge:return false
            owner_mod.catalog_bridge = bridge.new()
        orders = owner_mod.catalog_bridge.compose(orders, overrides, api)
        if not orders:return false
    catalog=orders.new()
    infantry_notes=registry.notes()
    catalog.notes=infantry_notes.duplicate()
    catalog.names=INFANTRY_LABELS.duplicate()
    catalog.notes[CommandLayer.Tool.BRADLEY]=hud.INFO
    catalog.names[CommandLayer.Tool.BRADLEY]=hud.TITLE.to_upper()
    for tool in fleet.cards.CARDS:
        catalog.notes[tool]=fleet.cards.DETAILS.get(tool,"Tornado IDS")
        catalog.names[tool]=fleet.cards.title(tool)
    catalog.wiesel=wiesel
    catalog.barracks_cards=barracks_cards
    if not catalog.install(g,sides,data):
        api.log_error("RTS scripts changed during installation. The Bundeswehr is disabled for this match.")
        return false
    if not overrides.is_empty():
        api.log_info("RTS compatibility active. " + get_parent().catalog_bridge.details)
    api.log_info("Bundeswehr infantry and vehicles active on sides %s." % str(sides))
    return true

func _entered(n):
    if n is Vehicle or n is Soldier:
        _fit.call_deferred(n)

func _fit(n):
    if not is_instance_valid(game) or game.cfg!=cfg or not is_instance_valid(n) or not n.is_inside_tree() or not owns(n.team):
        return
    var id=n.get_instance_id()
    if n is Vehicle:
        if n.dead:return
        if n.kind==Vehicle.Kind.BRADLEY and (vehicle._rigs.has(id) or (wiesel and wiesel.classify(n))):return
        if fleet:fleet.fit(n)
        if n.kind==Vehicle.Kind.BRADLEY and n.get_script()==Vehicle and vehicle._wanted and not vehicle._rigs.has(id) and not n.has_meta(&"bw_unit_id"):
            vehicle._fit(n)
        return
    if not n is Soldier or not n.cls or not profiles.ROLES.has(n.cls.kind):
        return
    if n.dead:
        # A client can receive a casualty before its first live scan.
        if not kits_by_id.has(id):uniform.keep_fallen(n,n.cls.kind)
        return
    if uniform.fallen.has(id):uniform.release_fallen(id)
    var old=kits_by_id.get(id)
    if old and old.kit!=n.cls:
        _release(id)
        old=null
    var handheld=uniform.handheld_mg(n)
    if not old or old.handheld!=handheld:
        # Rebuild from the original profile when mounting or leaving a gun.
        var base=old.base if old else n.cls
        var kit=profiles.make_kit(base,handheld)
        kits_by_id[id]={"body":n,"base":base,"kit":kit,"handheld":handheld}
        n.cls=kit
    var rifle=n.cls.kind==SoldierClass.Kind.RIFLEMAN
    if handheld:
        uniform._fit_mg3(n,id)
    elif uniform.gunners.has(id):
        uniform._restore_mg3(id)
    uniform.fit_body(n,id,rifle)

func _release(id,keep_body=false):
    var r=kits_by_id[id]
    if is_instance_valid(r.body) and r.body.cls==r.kit:
        r.body.cls=r.base
    if keep_body:
        uniform.keep_fallen(r.body,r.kit.kind)
    else:
        if uniform.rigs.has(id): uniform._restore(id)
        if uniform.gunners.has(id): uniform._restore_mg3(id)
    kits_by_id.erase(id)

func _scan():
    for id in kits_by_id.keys():
        var s=kits_by_id[id].body
        if not is_instance_valid(s) or not s.is_inside_tree() or not owns(s.team):
            _release(id)
        elif s.dead:
            _release(id,true)
        elif not s.cls or s.cls!=kits_by_id[id].kit:
            _release(id)
    for id in vehicle._rigs.keys():
        var r=vehicle._rigs[id]
        var v=r.source
        if not is_instance_valid(v) or v.dead or not v.is_inside_tree() or not owns(v.team) or v.kind!=Vehicle.Kind.BRADLEY:
            vehicle._restore(id)
        elif r.get("tuned",false):
            data.tune_store(r)
    for v in game.vehicles:
        if is_instance_valid(v) and owns(v.team): _fit(v)
    # Include individual Sandbox soldiers and replicas without squad metadata.
    var launchers={}
    for s in game.soldiers:
        if not is_instance_valid(s) or not s.cls or not owns(s.team) or not s.is_inside_tree():continue
        _fit(s)
        if not s.dead and s.cls.kind==SoldierClass.Kind.ROCKET:
            uniform._fit_pzf(s,launchers)
    uniform.update_fallen(sides,launchers)
    uniform.release_unused_launchers(launchers)
    if jaeger:jaeger.artwork.fit_marksmen(self)
    uniform._ensure_audio()

func _physics_process(delta):
    if fleet and not is_queued_for_deletion() and not get_tree().paused and api.is_in_match():
        fleet.physics(delta)
        if direct_fire:direct_fire.physics(delta)

func _refresh_marder_card(cmd):
    if not is_instance_valid(cmd) or (not sandbox_mode and (not owns(cmd.team) or cmd.spectating)):
        return
    var selected=cmd.selected_vehicles
    if selected.size()==1 and is_instance_valid(selected[0]) and vehicle._rigs.has(selected[0].get_instance_id()):
        hud.refresh_selection(vehicle._rigs)
    elif is_instance_valid(hud.dossier_card) or is_instance_valid(hud.overlay):
        hud._clear_selection()

func tick(delta):
    next_scan-=delta
    if next_scan<=0.0:
        next_scan=0.25
        _scan()
    vehicle._process(delta)
    fleet.tick(delta)
    wiesel.tick(delta)
    for group in barracks_cards.values():group.tick(delta)
    var cmd=game.command
    if direct_fire:direct_fire.bind_command(cmd)
    hud.refresh_milan_marks(vehicle._rigs,UnitWord.marks,cmd)
    _bind_marks(cmd.get("_unit_marks") if is_instance_valid(cmd) else null)
    _bind_dossier(cmd.get("_dossier") if is_instance_valid(cmd) else null)
    if barracks_hud and is_instance_valid(cmd):
        if catalog:catalog.bind_sidebar(cmd.get("_rts_sidebar"))
        barracks_hud.tick(cmd if owns(cmd.team) and not cmd.spectating else null)
    portraits._sync(cmd.get("_dossier") if is_instance_valid(cmd) else null)
    _refresh_marder_card(cmd)
    if not is_instance_valid(cmd) or (not sandbox_mode and (not owns(cmd.team) or cmd.spectating)):
        if not sandbox_mode:_infantry_cards(null)
        return
    if sandbox_mode:return
    var bar=cmd.get("_rts_sidebar")
    if not is_instance_valid(bar):
        _infantry_cards(null)
        return
    var tool=CommandLayer.Tool.BRADLEY
    var card=bar._cards.get(tool)
    # The sidebar can still hold a Bradley quote from before catalog.install().
    # Refresh the native purchase state along with the displayed amount.
    if is_instance_valid(card) and card.tool==tool and card.cost!=catalog.prices[tool]:
        bar._refresh(true)
        card=bar._cards.get(tool)
    if is_instance_valid(card) and card.get("tool")==tool:
        if card.label!="MARDER 1A3" or card.tooltip_text!=hud.tooltip(card) or card.texture!=hud.icon or (card.get("_image") is TextureRect and card._image.texture!=hud.icon):
            hud._card(card)
    _infantry_cards(bar)

func _infantry_cards(bar):
    # The faction drives this component manually. Let it own both picture
    # fields on all infantry tiles, including the rifle squad.
    var grid=bar.get("_grid") if is_instance_valid(bar) else null
    if is_instance_valid(grid) or not uniform.pictures.is_empty():
        uniform._update_cards(grid)
    for tool in infantry_notes:
        var c=bar._cards.get(tool) if is_instance_valid(bar) else null
        if not is_instance_valid(c) or c.get("tool")!=tool:c=null
        var saved=renamed_cards.get(tool)
        if saved and (not is_instance_valid(saved.card) or saved.card!=c):
            var old=saved.card
            if is_instance_valid(old) and old.tool==tool:
                if old.tooltip_text==saved.applied:old.tooltip_text=saved.tip
                if old.label==INFANTRY_LABELS.get(tool):
                    old.label=saved.label
                    _redraw_card(old)
            renamed_cards.erase(tool)
            saved=null
        if not c:continue
        if not saved:
            saved={"card":c,"label":c.label,"tip":c.tooltip_text,"applied":""}
            renamed_cards[tool]=saved
        elif c.tooltip_text!=saved.applied:
            saved.tip=c.tooltip_text
        if INFANTRY_LABELS.has(tool) and c.label!=INFANTRY_LABELS[tool]:
            c.label=INFANTRY_LABELS[tool]
            _redraw_card(c)
        var tip=infantry_notes[tool]
        if c.get("why"):tip+="\n"+c.why
        if c.tooltip_text!=tip:c.tooltip_text=tip
        saved.applied=tip

func _redraw_card(c):
    if c.get("_face") is CanvasItem:c._face.queue_redraw()
    c.queue_redraw()

func stop():
    if direct_fire:direct_fire.stop()
    _bind_dossier(null)
    _bind_marks(null)
    _team_names(true)
    if sandbox_groups:sandbox_groups.restore(self)
    if barracks_hud:barracks_hud.close()
    for group in barracks_cards.values():group.close()
    barracks_cards.clear()
    if is_instance_valid(game) and game.child_entered_tree.is_connected(_entered):
        game.child_entered_tree.disconnect(_entered)
    if wiesel:wiesel.close()
    if portraits:portraits.close()
    if fleet:fleet.stop()
    game=null
    cfg=null
    for id in kits_by_id.keys():_release(id)
    if catalog:catalog.restore()
    if is_instance_valid(uniform):_infantry_cards(null)
    if hud:
        hud.refresh_milan_marks({},UnitWord.marks,null)
        hud.restore()
    if is_instance_valid(vehicle):vehicle._mod_unload()
    if is_instance_valid(uniform):uniform._mod_unload()
    queue_free()

func _exit_tree():
    # An immediate game exit bypasses the normal end-of-match callback.
    if direct_fire:direct_fire.stop()
    if is_instance_valid(wiesel) and not wiesel.models.is_empty():wiesel.close()
    if fleet:fleet.dispose()

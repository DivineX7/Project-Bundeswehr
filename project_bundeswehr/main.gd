extends Node

const REPO_URL = "https://github.com/DivineX7/Project-Bundeswehr"
const RELEASE_URL = REPO_URL + "/releases/latest"
const ISSUES_URL = REPO_URL + "/issues"

# The engine only sees BLUE. Keep the two roles separate even in BLUE vs BLUE.
var api
var menu
var option
var side_row
var side_note
var nld_choice
var enemy_word
var selected := false
var enemy_bw := false
var last_enemy := -1
var pending := -1
var active
var reloaded_cards
var current_cfg
var session_script
var catalog_bridge
var sandbox
var mp
var mp_active := false
var was_visible := false
var skirmish := false
var disabled := false
var connections := []
var waiting_for_upgrade := false
# DefiladeWorks reads these two properties from its faction group. Keep its
# file search inside selector/ so other packs cannot pick up our game scripts.
var mod_dir := ""
var faction := {}
var selector_layer

func _mod_init(a):
    api=a
    _register_info()
    api.get_se().mods_changed.connect(_check_previous_copy)
    _check_previous_copy()

# Both IDs can be enabled in F9. Only one copy may attach to the game and network.
func _check_previous_copy():
    if api.get_se().mods.get("bw_fraktion",{}).get("status")=="loaded":
        if waiting_for_upgrade:return
        waiting_for_upgrade=true
        _stop_runtime()
        var warning="Project Bundeswehr paused. Close Defilade and move the old bw_fraktion folder out of mods."
        api.log_warn(warning)
        api.notify(warning,"warning",8.0)
        return
    if session_script:return
    waiting_for_upgrade=false
    _start_runtime()

func _start_runtime():
    set_process(true)
    process_mode=Node.PROCESS_MODE_ALWAYS
    process_priority=1100
    session_script=api.load_script("units.gd")
    if not session_script:
        set_process(false)
        return
    var pack=api.load_script("selector/bw_selector.gd")
    if pack:
        mod_dir=api.mod_dir.path_join("selector")
        faction=pack.PROFILE
        add_to_group(&"defilade_factions")
    var sb_script=api.load_script("sandbox.gd")
    if sb_script:
        sandbox=sb_script.new()
        sandbox.setup(api)
    var mp_script=api.load_script("multiplayer.gd")
    if mp_script:
        mp=mp_script.new()
        mp.setup(api)
    _update_menu(api.get_game())
    var g=api.get_game()
    if api.is_in_match() and is_instance_valid(g) and is_instance_valid(g.command) and not _conflict():
        if g.vehicles.any(func(v):return is_instance_valid(v) and v.has_meta(&"bw_unit_id")):
            reloaded_cards=session_script.new()
            add_child(reloaded_cards)
            reloaded_cards.recover_wiesel_cards(api,g)
    api.log_info("Bundeswehr ready for single-player and multiplayer in Skirmish RTS and Sandbox.")

func _register_info():
    api.register_setting("github", {
        "type": "action", "label": "Get latest version", "description": RELEASE_URL,
        "callback": func(_pressed): OS.shell_open(RELEASE_URL)
    })
    api.register_setting("issues", {
        "type": "action", "label": "Report a bug", "description": ISSUES_URL,
        "callback": func(_pressed): OS.shell_open(ISSUES_URL)
    })

func _conflict():
    return api.get_se().mods.get("bundeswehr",{}).get("status")=="loaded"

func _listen(sig,fn):
    sig.connect(fn)
    connections.append([sig,fn])

func _selector():
    if faction.is_empty():return null
    var provider=api.get_se().mods.get("defilade_faction_profiles",{}).get("instance")
    if not is_instance_valid(provider) or not provider.has_method("accepts_factions"):return null
    # During initial load the instance can exist before its profile book.
    var profiles=provider.get("PROFILES")
    if not profiles is Array or profiles.is_empty():return null
    if provider.accepts_factions()!=1:return null
    return provider

func _selector_open():
    # A loaded selector may be disabled in F9 or have rejected this menu.
    # Only give up our standalone controls when our profile is selectable.
    var provider=_selector()
    if not provider:return false
    var picker=provider.get_node_or_null("Selector")
    if not is_instance_valid(picker) or picker.get("_menu")!=menu or picker.get("_open")!=true:return false
    return provider.PROFILES.any(func(row):return row.get("mod")==faction.id and row.get("id")==faction.id)

func queue_selector_match(layer):
    # The selector resolves random picks, enemy roles and saved matches.
    # Wait for the same match's command and supply nodes before starting.
    if not api or api.is_online_mp() or layer.get_parent()!=_selector():return
    if not layer.cfg or (active and current_cfg==layer.cfg):return
    pending=-1
    selector_layer=layer

func _place_row():
    # NLD also inserts after Rebels, sometimes after our first menu tick.
    # Keep one stable order and save vertical space when both are installed.
    var page=menu._side_page
    var choice=page.get_node_or_null("NldChoice")
    if side_row.get_parent()==page and is_same(choice,nld_choice):return
    nld_choice=choice
    var anchor=choice if choice else menu._side_buttons[2].get_parent()
    if not side_row.get_parent():page.add_child(side_row)
    if anchor.get_parent()==page:
        var after=anchor.get_index()+1
        if side_row.get_index()<anchor.get_index():after-=1
        page.move_child(side_row,after)
    if is_instance_valid(side_note):side_note.visible=not choice

func _nld_selected(enemy):
    var nld=api.get_se().mods.get("nld_army",{}).get("instance")
    if not is_instance_valid(nld) or not is_instance_valid(nld.get("side")):return false
    if not enemy and nld.has_method("opt") and nld.opt("missions","Never")=="My side":return true
    if not nld.side.has_method("role"):return false
    var role=nld.side.role()
    return role=="Both" or role==("The enemy" if enemy else "Me")

func _update_menu(g):
    if not is_instance_valid(g):return
    var m=g.get("tester_menu")
    if not is_instance_valid(m):return
    if not is_instance_valid(menu) or m!=menu:
        _remove_menu()
        if not m.get("_side_buttons") is Array or m._side_buttons.size()<3 or not is_instance_valid(m.get("_side_page")):
            return
        menu=m
        pending=-1
        for b in m._single_page.find_children("*","Button",true,false):
            _listen(b.pressed,_mode.bind(b.text=="SKIRMISH RTS"))
        for b in m._side_buttons:
            _listen(b.pressed,_stock)
        for b in m._side_page.find_children("*","Button",true,false):
            for connection in b.pressed.get_connections():
                if connection.callable.get_method()==&"_cycle_enemy":
                    enemy_word=b.get_child(0) if b.get_child_count()>0 else null
                    _listen(b.pressed,_cycle)
        _listen(m.play_pressed,_launch)
        var blue=m._side_buttons[0]
        # Reuse the native row's typography, wrapping and spacing.
        side_row=blue.get_parent().duplicate(0)
        side_row.name="BundeswehrRow"
        option=side_row.get_child(blue.get_index())
        for label in side_row.find_children("*","Label",true,false):
            if not option.is_ancestor_of(label):
                side_note=label
                label.text="German forces with G36 rifles, Marder IFVs and MARS rocket artillery."
                break
        option.name="BundeswehrTest"
        option.text="BUNDESWEHR"
        option.tooltip_text="German infantry, wheeled and tracked vehicles, helicopters and Tornado jets."
        for child in option.get_children():
            child.free()
        var mark=m._side_marks[0].get_script().new()
        mark.name="Mark"
        mark.colour=Color("82b383")
        mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
        option.add_child(mark)
        mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        side_row.hide()
        _listen(option.pressed,_choose)
    if not is_instance_valid(option):return
    _place_row()
    var hosted=_lan_host()
    var solo=skirmish and not menu._net_role
    var supported=((hosted or solo) and not menu.infantry and not menu.three_sides
        and not menu._on_net and not menu._on_host and not menu._on_join)
    var shown=supported and menu._side_page.is_visible_in_tree()
    if shown and solo and _selector_open():
        if selected or enemy_bw:_reset()
        shown=false
    if shown and not was_visible and hosted:
        selected=bool(mp.direct & 1) and menu.faction_idx==0
        enemy_bw=bool(mp.direct & 2) and menu.enemy_idx==0
    was_visible=shown
    side_row.visible=shown
    if not shown:
        # Seats and map selection hide the side page within the same skirmish.
        # LAN hosts restore both choices from mp.direct when the page reopens.
        var keep=solo and supported and menu.visible and not menu._single_page.is_visible_in_tree()
        if not keep and (selected or enemy_bw):_reset()
        return
    var conflict=_conflict()
    if disabled!=conflict or option.disabled!=conflict:
        disabled=conflict
        option.disabled=conflict
        option.tooltip_text="Disable the older Bundeswehr mod in F9." if conflict else "German infantry, wheeled and tracked vehicles, helicopters and Tornado jets."
        if conflict:_reset()
    if selected and menu.faction_idx!=Faction.Kind.BLUE:selected=false
    if enemy_bw and (menu.enemy_idx!=Faction.Kind.BLUE or (solo and _nld_selected(true))):enemy_bw=false
    last_enemy=menu.enemy_idx
    _paint()

func _lan_host():
    return mp and is_instance_valid(mp.net) and mp.net.is_host() and is_instance_valid(menu) and menu._net_role and not menu._on_lobby

func _sync_mp():
    if _lan_host():mp.direct=int(selected)+2*int(enemy_bw)

func _mode(is_rts):
    skirmish=is_rts
    pending=-1
    _reset()

func _choose():
    if disabled or not was_visible:return
    menu._side_buttons[0].pressed.emit()
    selected=true
    if not _lan_host() or menu.enemy_idx!=0:enemy_bw=false
    _sync_mp()
    _paint()

func _stock():
    selected=false
    _sync_mp()
    _paint()

func _cycle():
    if not was_visible or disabled:return
    # Extra opponent after BLUFOR. A second click follows the normal cycle.
    if (_lan_host() or (not selected and not _nld_selected(true))) and not enemy_bw and last_enemy==0 and menu.enemy_idx==1:
        menu.enemy_idx=0
        enemy_bw=true
    else:
        enemy_bw=false
    last_enemy=menu.enemy_idx
    _sync_mp()
    _paint()

func _paint():
    if not is_instance_valid(menu) or not is_instance_valid(option):return
    var mark=option.get_node("Mark")
    if mark.on!=selected:
        mark.on=selected
        mark.queue_redraw()
    var color=Color("a7db9e") if selected else Color(0.74,0.77,0.8)
    if option.get_theme_color("font_color")!=color:
        option.add_theme_color_override("font_color",color)
    var blue=menu._side_buttons[0]
    var own=menu._side_marks[0]
    if selected:
        if own.on:
            own.on=false
            own.queue_redraw()
        if blue.get_theme_color("font_color")!=Color(0.74,0.77,0.8):
            blue.add_theme_color_override("font_color",Color(0.74,0.77,0.8))
    if is_instance_valid(enemy_word) and menu.enemy_idx>=0 and menu.enemy_idx<menu._side_buttons.size():
        if enemy_bw:enemy_word.text="BUNDESWEHR"
        elif enemy_word.text=="BUNDESWEHR":enemy_word.text=menu._side_buttons[menu.enemy_idx].text

func _launch(_map):
    pending=-1
    if disabled or not was_visible or not skirmish or not is_instance_valid(menu) or menu.spectate:return
    if selected and menu.faction_idx==0:pending=0
    elif enemy_bw and menu.enemy_idx==0 and not _nld_selected(true):pending=1
    api.log_info("Selected Bundeswehr for team %d" % pending)

func _reset():
    var marked=selected
    selected=false
    enemy_bw=false
    if is_instance_valid(menu) and is_instance_valid(option):
        if marked:menu._mark_side()
        _paint()

func _remove_menu():
    _reset()
    for pair in connections:
        if is_instance_id_valid(pair[0].get_object_id()) and pair[0].is_connected(pair[1]):
            pair[0].disconnect(pair[1])
    connections.clear()
    if is_instance_valid(side_row):
        side_row.hide()
        side_row.queue_free()
    side_row=null
    side_note=null
    nld_choice=null
    menu=null
    option=null
    enemy_word=null
    was_visible=false
    skirmish=false

func _release_cards():
    if is_instance_valid(reloaded_cards):
        if reloaded_cards.wiesel:reloaded_cards.wiesel.fill_tow_countdowns(UnitWord.marks,null)
        reloaded_cards._bind_dossier(null)
        reloaded_cards._bind_marks(null)
        reloaded_cards.queue_free()
    reloaded_cards=null

func _stop():
    _release_cards()
    if sandbox:sandbox.end_match()
    if is_instance_valid(active):
        if active.wiesel:active.wiesel.fill_tow_countdowns(UnitWord.marks,null)
        active.stop()
    active=null
    current_cfg=null
    mp_active=false

func _network_match(g,delta):
    pending=-1
    if not mp or not g.cfg or g.match_over or not mp.allowed:return
    var sb=g.cfg.mode==MatchConfig.Mode.SANDBOX
    if not active:
        if sb:
            if not sandbox or not g.get("sandbox"):return
        elif g.cfg.mode!=MatchConfig.Mode.RTS or not g.command or not g.supply:return
        var sides=mp.teams(g)
        if sides.is_empty():return
        if sb:
            sandbox.pending=sides.duplicate()
            sandbox.begin_match(g)
        current_cfg=g.cfg
        mp_active=true
        active=session_script.new()
        add_child(active)
        if not active.start(api,g,sides.front(),sides):
            _stop()
            return
        var sync=api.load_script("mg3_sync.gd")
        if sync:active.add_child(sync.new())
        var artillery_sync=api.load_script("components/pzh2000/sync.gd")
        if artillery_sync:active.add_child(artillery_sync.new())
        api.log_info("MP · Bundeswehr active on sides %s" % str(sides))
    active.tick(delta)
    if sb:sandbox.deployment(g)

func _process(delta):
    if not api:return
    var g=api.get_game()
    if not is_instance_valid(g):return
    if mp:
        mp.bind_game(g)
        mp.allowed=not _conflict()
    if reloaded_cards and (active or not api.is_in_match() or reloaded_cards.cfg!=g.cfg or g.match_over or _conflict()):
        _release_cards()
    if not api.is_in_match():
        selector_layer=null
        if active:_stop()
        _update_menu(g)
        if mp:mp.menu_tick(g)
        if sandbox:sandbox.menu_tick(g, not _conflict(), mp)
        return
    var online=api.is_online_mp() or (mp and mp.is_lobby_host())
    if active and (current_cfg!=g.cfg or g.match_over or _conflict() or mp_active!=online):
        _stop()
    var session=active if active else reloaded_cards
    if session and session.wiesel:
        session.wiesel.refresh_tow_marks(UnitWord.marks,g.command)
    if online:
        selector_layer=null
        _network_match(g,delta)
        return
    if g.cfg and g.cfg.mode==MatchConfig.Mode.SANDBOX:
        pending=-1
        selector_layer=null
        if not sandbox:return
        if _conflict() or g.match_over:
            sandbox.end_match()
            return
        if not active and sandbox.pending.size()>0 and g.get("sandbox")!=null:
            var sides=sandbox.begin_match(g)
            if sides.is_empty():return
            current_cfg=g.cfg
            active=session_script.new()
            add_child(active)
            if not active.start(api,g,sides.front(),sides):
                _stop()
                return
        if active:
            active.tick(delta)
            sandbox.deployment(g)
        return
    var picked=is_instance_valid(selector_layer) and selector_layer.cfg==g.cfg and not selector_layer.sides.is_empty()
    if (pending>=0 or picked) and not active and g.cfg and g.command and g.supply:
        var sides=selector_layer.sides.duplicate() if picked else [pending]
        selector_layer=null
        pending=-1
        if g.cfg.mode!=MatchConfig.Mode.RTS or g.cfg.infantry or g.match_over or _conflict():
            return
        if picked and g.cfg.factions.size()!=2:return
        # A remembered selector pick can outlive a click on Netherlands.
        # Never attach two sets of vehicles to the same BLUE team.
        if api.get_se().mods.has("nld_army"):
            var player=api.get_player_team()
            for side in sides.duplicate():
                if _nld_selected(side!=player):
                    sides.erase(side)
                    api.notify("Netherlands selected on this side. Clear that choice to play Bundeswehr.","info",6.0)
            if sides.is_empty():return
        for team in sides:
            if Game.faction_of(team)!=Faction.Kind.BLUE:return
        current_cfg=g.cfg
        active=session_script.new()
        add_child(active)
        if not active.start(api,g,sides.front(),sides):
            _stop()
            return
        if picked:api.log_info("DefiladeWorks · Bundeswehr active on sides %s." % str(sides))
        else:api.notify("Bundeswehr" if sides.front()==0 else "Enemy · Bundeswehr")
    if active:active.tick(delta)

func _stop_runtime():
    set_process(false)
    if is_in_group(&"defilade_factions"):remove_from_group(&"defilade_factions")
    faction={}
    selector_layer=null
    _stop()
    _remove_menu()
    if mp:mp.close()
    mp=null
    if sandbox:sandbox.close()
    sandbox=null
    catalog_bridge=null
    session_script=null
    pending=-1

func _mod_unload():
    api.get_se().mods_changed.disconnect(_check_previous_copy)
    _stop_runtime()
    api=null

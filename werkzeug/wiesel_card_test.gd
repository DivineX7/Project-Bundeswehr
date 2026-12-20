extends Node
var api
class WieselDossierFixture extends Control:
    var _dossier = self
    var _hulls := []
    var _hull_card = self
    var vm = {"name":"M2A3","arms":[]}
    func show_hull(data): vm=data
func _mod_init(a):
    if not "--bw-check" in OS.get_cmdline_user_args(): return
    api=a
    process_mode = Node.PROCESS_MODE_ALWAYS
    begin.call_deferred()
func begin():
    var g=api.get_game()
    var c=MatchConfig.new()
    c.mode=MatchConfig.Mode.RTS
    c.map_seed=634
    c.scale_index=0
    c.supplies=2000
    c.factions[0]=Faction.Kind.BLUE
    c.factions[1]=Faction.Kind.RED
    g._menu_backdrop=false
    g._menu_in_match=true
    g.tester_menu.hide()
    g._start_match(c)
    get_tree().create_timer(260).timeout.connect(get_tree().quit)
    var u=api.get_se().get_node("Mod_bundeswehr/Mod_bundeswehr_units")
    var id="bw_wiesel_mk20"
    for i in 100:
        await get_tree().create_timer(0.5).timeout
        if g.command and g.supply and g.command._nearest_own_base().is_finite() and g.command._rts_sidebar:
            break
    await get_tree().create_timer(2.0).timeout
    var bar=g.command._rts_sidebar
    var grid=bar._grid
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(0.8).timeout
    var card=u.buttons[id]
    print("LOCKED ",card.label," ",card.disabled," ",card.why," ",card.cost," ",card.men)
    print("MATCH ",get_tree().paused," ",g.match_over," ",g.supply.balance(0,0))
    get_tree().paused=false
    await get_tree().create_timer(3.0).timeout
    var base=g.command._nearest_own_base()
    var f=g.supply.build_facility(base+Vector3(26,0,10),0,Facility.Kind.FACTORY)
    print("FACTORY ",f," ",base," ",f.supplied()," ",g.soldiers.size())
    for i in 65:
        if i%10==0:print("BUILD ",i," ",f.built," ",f.builders," ",f.site_done()," ",get_tree().paused," ",g.supply.balance(0,0))
        if f.built: break
        await get_tree().create_timer(1).timeout
    await get_tree().create_timer(0.8).timeout
    var anchor=bar._cards[CommandLayer.Tool.BRADLEY]
    print("CARD_READY ",card.disabled," ",card.cost," ",card.men," ",card._image.texture," ",card.get_index()," ",anchor.get_index()," ",g.command.selected_facility)
    if card.disabled or card.get_index()!=anchor.get_index()+1 or card.men!=2 or not card._image.texture:
        print("BLOCK ",card.why," ",f.built," ",f.supplied())
        get_tree().quit(2)
        return
    var tow_id="bw_wiesel_tow"
    var tow=u.buttons[tow_id]
    if tow.get_index()!=card.get_index()+1 or tow.men!=2 or tow.cost<=card.cost or tow._image.texture==card._image.texture:
        get_tree().quit(3)
        return
    print("TOW_CARD ",tow.cost," ",tow.get_index()," ",tow.label)
    var count=grid.get_child_count()
    var balance=g.supply.balance(0,0)
    card.pressed.emit()
    await get_tree().create_timer(0.6).timeout
    print("QUEUE ",card.queued_count," ",card.seconds," ",card.disabled," ",u.pending)
    if u.pending.size()!=1 or card.disabled: return
    card.pressed.emit()
    if not u.pending.is_empty() or g.supply.balance(0,0)<balance: return
    print("CANCEL_OK")
    card.pressed.emit()
    bar._select_category(RtsSidebar.CAT_INFANTRY)
    await get_tree().create_timer(0.6).timeout
    if u.buttons.has(id):return
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(0.8).timeout
    print("RESTORED ",grid.get_child_count()," ",u.buttons[id].queued_count," ",u.buttons[id].seconds)
    if grid.get_child_count()!=count or u.buttons[id].queued_count!=1:return
    while not u.pending.is_empty(): await get_tree().create_timer(0.5).timeout
    var units=g.vehicles.filter(func(v):return v.get_meta("bw_unit_id","")==id)
    print("DELIVERY ",units," ",g.supply.balance(0,0)," ",u.failed)
    if units.size()!=1 or units[0].hp!=65.0:return
    await get_tree().create_timer(.6).timeout
    # The opening budget only covers one Wiesel after building the factory.
    # Fund the second order through the game's own supply ledger.
    g.supply.credit(0,u.buttons[tow_id].cost,0)
    u.rules.invalidate(0)
    await get_tree().create_timer(.6).timeout
    tow=u.buttons[tow_id]
    if tow.disabled:
        print("TOW_BLOCKED ",tow.why)
        get_tree().quit(4)
        return
    tow.pressed.emit()
    if u.pending.size()!=1 or u.pending.values()[0].id!=tow_id:return
    while not u.pending.is_empty(): await get_tree().create_timer(.5).timeout
    var launchers=g.vehicles.filter(func(v):return v.get_meta("bw_unit_id","")==tow_id)
    if launchers.size()!=1 or launchers[0].hull_ammo.tows!=4 or launchers[0].hp!=65.0:return
    var panel=WieselDossierFixture.new()
    add_child(panel)
    panel._hulls=launchers
    u._refresh_dossier(panel)
    if panel.vm.name!="Wiesel 1 TOW" or panel.vm.arms.size()!=1 or panel.vm.arms[0].word!="TOW  4/4":return
    panel._hulls=units
    u._refresh_dossier(panel)
    if panel.vm.name!="Wiesel 1 MK20" or not panel.vm.arms[0].word.begins_with("20 mm"):return
    panel.queue_free()
    print("WIESEL_CARD_OK ",units[0].label()," ",launchers[0].label())
    api.get_se().get_node("Mod_bundeswehr")._mod_unload()
    await get_tree().process_frame
    get_tree().quit()

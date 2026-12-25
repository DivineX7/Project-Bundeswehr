extends Node

const ID = "bw_panzergrenadiere"
const T = CommandLayer.Tool
const K = SoldierClass.Kind
var failed=false

func expect(ok,what):
    if not ok:
        failed=true
        print("PG FAIL ",what)

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    process_mode=Node.PROCESS_MODE_ALWAYS
    get_tree().create_timer(240,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred(api.get_game(),api.get_se().get_node("Mod_bw_fraktion"))

func check(game,bw):
    var cfg=MatchConfig.new()
    cfg.mode=MatchConfig.Mode.RTS
    cfg.factions[0]=Faction.Kind.BLUE
    cfg.factions[1]=Faction.Kind.BLUE
    cfg.map_seed=81752
    cfg.rts_enemy_general=false
    cfg.rts_supply=5000
    bw.pending=0
    game._start_match(cfg)
    while not bw.active or not is_instance_valid(game.command) or not is_instance_valid(game.supply):
        await get_tree().create_timer(0.25,true,false,true).timeout
    get_tree().paused=false
    await get_tree().create_timer(2).timeout
    var cmd=game.command
    var net=game.supply
    var owner=cmd.force
    var bar=cmd._rts_sidebar
    var guard=bw.active.guard
    var pg=bw.active.barracks_cards[ID]
    bar._select_category(RtsSidebar.CAT_INFANTRY)
    await get_tree().create_timer(1).timeout
    var card=pg.card
    if not is_instance_valid(card):
        print("PG FAIL infantry card missing")
        get_tree().quit(1)
        return
    expect(card.label=="PANZERGRENADIERE" and card.cost==300 and card.men==6,"quote")
    expect(card.get_index()==guard.card.get_index()+1 and not card.why.is_empty(),"position and barracks lock")
    expect(card.texture and card.texture==pg.portrait and card._image.texture==pg.portrait and card.texture!=guard.portrait,"portrait")
    expect(pg.mark and pg.mark!=guard.mark and not card.has_node("SquadMark"),"symbol only on map")
    pg.portrait.get_image().save_png(OS.get_environment("APPDATA").path_join("Mechanized-Infantry.png"))
    pg.mark.get_image().save_png(OS.get_environment("APPDATA").path_join("Mechanized-Infantry-Icon.png"))
    var at=cmd._nearest_own_base()+Vector3(26,0,10)
    var f=Facility.new()
    net.add_child(f)
    f.host=Facility.host_for(game,at,0,Facility.NEAR_BASE,owner)
    f.setup(game,net,0,Facility.Kind.BARRACKS,at)
    net.facilities.append(f)
    if not f.produced.is_connected(net._on_produced):f.produced.connect(net._on_produced)
    f.built=true
    f.force=owner
    await get_tree().create_timer(1).timeout
    var excess=ceili(net.men(0,owner)-net.men_max(0,owner))
    if excess>0:net.spend_men(0,excess,owner)
    var money=net.balance(0,owner)
    var men=net.men(0,owner)
    expect(not pg.submit(f,ID,1,owner,false) and not pg.submit(f,guard.ID,0,owner,false),"wrong faction or ID")
    card.pressed.emit()
    expect(money-net.balance(0,owner)==300 and men-net.men(0,owner)==6,"payment")
    expect(is_equal_approx(f.cycle_time(),38.4),"six-person cycle")
    var click=InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_RIGHT
    click.pressed=true
    pg.tick(1)
    card._gui_input(click)
    expect(f.queue.is_empty() and net.balance(0,owner)==money and net.men(0,owner)==men,"right-click refund")
    card.pressed.emit()
    guard.card.pressed.emit()
    expect(not pg.submit(f,ID,0,owner,false) and f.queue.size()==2,"insufficient manpower")
    net.credit_men(0,12,owner)
    expect(cmd._buy_unit_now(T.SQ_SAPPERS,false,false),"accept engineer")
    card.pressed.emit()
    print("PG mixed queue ",f.queue_paid)
    expect(cmd.queue_state(T.SQ_SAPPERS).count==1 and pg.rules.state(game,ID).count==2 and guard.rules.state(game,guard.ID).count==1,"independent counts")
    cmd.cancel_unit(T.SQ_SAPPERS)
    card._gui_input(click)
    expect(f.queue.size()==2 and f.queue_paid[0].x==300 and f.queue_paid[1].x==135,"cancel last matching entry")
    var before=game.soldiers.duplicate()
    var original=SquadCards.def(0).men_i
    f.tick(f.cycle_time()+0.1)
    var sq=game.squads.back()
    var added=game.soldiers.filter(func(s):return s not in before)
    expect(added.size()==6 and is_same(original,SquadCards.def(0).men_i),"delivery and roster restoration")
    cmd.select_squad(sq,false,false)
    f.tick(f.cycle_time()+0.1)
    expect(game.squads.back().get_meta("made_kinds",[]).count(K.RIFLEMAN)==6,"guard delivery")
    await get_tree().create_timer(1).timeout
    var roles=[]
    var uniform=bw.active.uniform
    for soldier in added:
        var k=soldier.cls.kind
        var id=soldier.get_instance_id()
        roles.append(k)
        expect(soldier.force==owner and uniform.rigs.has(id),"owner and Flecktarn")
        if k==K.RIFLEMAN:expect(uniform.rifles.has(id) and soldier.cls.damage==15,"G36")
        if k==K.LMG:expect(uniform.gunners.has(id) and is_equal_approx(soldier.cls.fire_interval,0.05) and soldier.ammo==100 and soldier.spare_mags==12,"MG3")
        if k==K.ROCKET:
            expect(soldier.rockets==4 and soldier.cls.rockets==4,"full AT ammunition")
            expect(uniform.pzf_slots.values().filter(func(r):return soldier.is_ancestor_of(r.part)).size()==2,"Panzerfaust model")
            expect(uniform.reserve_slots.values().filter(func(r):return soldier.is_ancestor_of(r[0])).size()==3,"Panzerfaust reserves")
    print("PG delivered ",roles," roster ",sq.get_meta("made_kinds",[])," members ",sq.members.size()," launchers ",uniform.pzf_slots.size())
    expect(roles.count(K.RIFLEMAN)==3 and roles.count(K.LMG)==1 and roles.count(K.ROCKET)==2,"composition")
    var hud=cmd._unit_marks
    hud._refresh()
    pg.sync_marks(cmd)
    expect(hud.ours.any(func(e):return e.sq==sq and e.fig==pg.FIG and UnitFigures.texture(e.faction,e.fig,e.kind)==pg.mark),"tactical mark")
    expect(not hud.ours.any(func(e):return e.sq!=sq and e.fig==pg.FIG),"unrelated marks")
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(0.5).timeout
    expect(not is_instance_valid(pg.card),"tab switch")
    if not failed:print("PG_OK")
    get_tree().quit(1 if failed else 0)

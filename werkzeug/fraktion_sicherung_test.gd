extends Node

var game
var bw
var failed=false

func expect(ok,msg):
    if not ok:
        print("GUARD FAIL ",msg)
        failed=true

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    process_mode = Node.PROCESS_MODE_ALWAYS
    game = api.get_game()
    bw = api.get_se().get_node("Mod_bw_fraktion")
    get_tree().create_timer(240,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred()

func check():
    var cfg = MatchConfig.new()
    cfg.mode = MatchConfig.Mode.RTS
    cfg.factions[0] = Faction.Kind.BLUE
    cfg.factions[1] = Faction.Kind.BLUE
    cfg.map_seed = 81752
    cfg.rts_enemy_general = false
    cfg.rts_supply=5000
    bw.pending = 0
    game._start_match(cfg)
    for i in 200:
        await get_tree().create_timer(0.25,true,false,true).timeout
        if bw.active and is_instance_valid(game.command) and is_instance_valid(game.supply) and game.command._rts_sidebar:break
    if not bw.active:
        print("SETUP_FAILED")
        get_tree().quit(1)
        return
    get_tree().paused = false
    await get_tree().create_timer(2).timeout
    var cmd = game.command
    var net = game.supply
    var bar = cmd._rts_sidebar
    bar._select_category(RtsSidebar.CAT_INFANTRY)
    await get_tree().create_timer(1).timeout
    bar._refresh(true)
    await get_tree().create_timer(0.4).timeout
    var guard=bw.active.guard
    var c=guard.card
    if not is_instance_valid(c):
        print("GUARD FAIL missing card")
        get_tree().quit(1)
        return
    print("GUARD CARD ",c.label," ",c.cost," ",c.men," ",c.why," ",c.get_index()," ",bar._grid.get_child_count())
    expect(c.cost==135 and c.men==6 and c.label=="SICHERUNGSGRUPPE","label/quote")
    expect(c.get_index()==bar._cards[CommandLayer.Tool.SQ_RIFLES].get_index()+1,"position")
    expect(c.texture and c.texture==c._image.texture and c.texture!=bar._cards[CommandLayer.Tool.SQ_RIFLES].texture,"art")
    var img=c.texture.get_image()
    img.save_png(OS.get_environment("APPDATA").path_join("Sicherungsgruppe.png"))
    var mark=guard.mark
    expect(mark and c.get_node("GuardMark").texture==mark,"shield mark")
    if mark:mark.get_image().save_png(OS.get_environment("APPDATA").path_join("Sicherungsgruppe-Icon.png"))
    expect(not c.why.is_empty(),"no barracks")
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(0.6).timeout
    expect(not is_instance_valid(guard.card),"tab switch")
    var at=cmd._nearest_own_base()+Vector3(26,0,10)
    var f=Facility.new()
    net.add_child(f)
    f.host=Facility.host_for(game,at,0,Facility.NEAR_BASE,cmd.force)
    f.setup(game,net,0,Facility.Kind.BARRACKS,at)
    net.facilities.append(f)
    if not f.produced.is_connected(net._on_produced):f.produced.connect(net._on_produced)
    f.built=true
    f.force=cmd.force
    bar._select_category(RtsSidebar.CAT_INFANTRY)
    await get_tree().create_timer(1).timeout
    bar._refresh(true)
    await get_tree().create_timer(0.5).timeout
    c=guard.card
    var tool=CommandLayer.Tool.SQ_SAPPERS
    var owner=cmd.force
    var excess=ceili(net.men(0,owner)-net.men_max(0,owner))
    if excess>0:net.spend_men(0,excess,owner)
    var money=net.balance(0,owner)
    var men=net.men(0,owner)
    c.pressed.emit()
    print("GUARD FIRST ",f.queue," ",f.queue_paid," ",c.why," ",cmd.queue_state(tool)," ",guard.rules.state(game,guard.ID))
    expect(money-net.balance(0,owner)==135 and men-net.men(0,owner)==6,"payment")
    expect(cmd.queue_state(tool).count==0 and guard.rules.state(game,guard.ID).count==1,"queue split")
    var click=InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_RIGHT
    click.pressed=true
    guard.tick(1)
    c._gui_input(click)
    expect(f.queue.is_empty() and net.balance(0,owner)==money and net.men(0,owner)==men,"cancel")
    print("GUARD REFUND ",f.queue," ",net.balance(0,owner)-money)
    cmd._buy_unit_now(tool,false,false)
    c.pressed.emit()
    print("GUARD MIX ",f.queue," ",f.queue_paid," ",cmd.queue_state(tool))
    expect(cmd.queue_state(tool).count==1,"engineer count")
    cmd.cancel_unit(tool)
    print("GUARD CANCEL ",f.queue," ",f.queue_paid)
    expect(f.queue.size()==1 and f.queue_paid[0].x==135,"engineer cancel preserves guard")
    expect(cmd._buy_unit_now(tool,false,false),"accept engineer")
    var roles=[]
    var saved=SquadCards.def(0).men_i
    var guards=[]
    var guard_squad
    for i in 3:
        if i==2:
            # A fresh barracks may have fewer than 21 personnel for all
            # three orders at once. Replenish before testing the old card.
            net.credit_men(0,9,owner)
            expect(cmd._buy_unit_now(CommandLayer.Tool.SQ_RIFLES,false,false),"accept rifle squad")
        var prev=game.soldiers.duplicate()
        var existing=game.squads.duplicate()
        f.tick(f.cycle_time()+0.1)
        var added=[]
        for s in game.soldiers:
            if s not in prev:
                added.append(s.cls.kind)
                if i==0:guards.append(s)
                expect(s.force==owner,"owner")
        print("GUARD DELIVER ",i," ",added," ",f.queue," ",f.last_paid)
        roles.append(added)
        if i==0:
            for sq in game.squads:
                if sq not in existing:
                    guard_squad=sq
                    print("GUARD SQUAD ",sq.get_meta("made_kinds",[]))
                    cmd.select_squad(sq,false,false)
        expect(is_same(saved,SquadCards.def(0).men_i),"rifle roster restored")
    expect(roles[0].size()==6 and roles[0].count(SoldierClass.Kind.RIFLEMAN)==6,"six rifles")
    expect(roles[1].size()==6 and roles[1].count(SoldierClass.Kind.ENGINEER)==4,"engineers")
    expect(roles[2].size()==9 and roles[2].count(SoldierClass.Kind.RIFLEMAN)==6,"standard rifles")
    await get_tree().create_timer(1).timeout
    for soldier in guards:
        var id=soldier.get_instance_id()
        expect(bw.active.uniform.rifles.has(id) and bw.active.uniform.rigs.has(id),"G36 sound and uniform")
        expect(soldier.cls.damage==15 and is_equal_approx(soldier.cls.fire_interval,0.115),"G36 profile")
    var hud=cmd._unit_marks
    hud._refresh()
    guard.sync_marks(cmd)
    var found=false
    for entry in hud.ours:
        if entry.sq==guard_squad and guard_squad:
            found=true
            print("GUARD MARK ",entry.fig," ",entry.kind," ",UnitFigures._tex.keys())
            expect(entry.fig==guard.FIG and UnitFigures.texture(entry.faction,entry.fig,entry.kind)==mark,"map symbol")
        else:
            expect(entry.fig!=guard.FIG,"unrelated mark")
    expect(found,"security group on map")
    guard.sync_marks(cmd,true)
    expect(not hud.ours.any(func(e):return e.fig==guard.FIG),"restore marks")
    if not failed:print("GUARD_OK")
    get_tree().quit(1 if failed else 0)

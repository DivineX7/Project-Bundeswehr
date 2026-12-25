extends Node

var game
var bw
var failed=false

func expect(ok,msg):
    if not ok:
        print("JAEGER FAIL ",msg)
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
    var j=bw.active.jaeger
    var c=j.card
    if not is_instance_valid(c):
        print("JAEGER FAIL missing card")
        get_tree().quit(1)
        return
    var tool=CommandLayer.Tool.SQ_RIFLES
    expect(c.cost==330 and c.men==9 and c.label=="JÄGERGRUPPE","label/quote")
    var pg=bw.active.barracks_cards["bw_panzergrenadiere"]
    expect(c.get_index()==pg.card.get_index()+1,"position")
    expect(c.texture and c.texture==c._image.texture and c.texture!=bar._cards[tool].texture and c.texture!=bw.active.guard.portrait,"art")
    var dir=OS.get_environment("APPDATA")
    c.texture.get_image().save_png(dir.path_join("Light-Infantry.png"))
    expect(j.mark and not c.has_node("SquadMark"),"symbol only on map")
    if j.mark:
        var icon=j.mark.get_image()
        icon.save_png(dir.path_join("Light-Infantry-Icon.png"))
        var bg=Image.create(160,120,false,Image.FORMAT_RGBA8)
        bg.fill(Color("253129"))
        icon.clear_mipmaps()
        bg.blend_rect(icon,Rect2i(Vector2i.ZERO,icon.get_size()),Vector2i(15,12))
        bg.save_png(dir.path_join("Light-Infantry-Preview.png"))
    expect(not c.why.is_empty(),"no barracks")
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(.6).timeout
    expect(not is_instance_valid(j.card),"vehicle tab")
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
    await get_tree().create_timer(.5).timeout
    c=j.card
    var owner=cmd.force
    var extra=ceili(net.men(0,owner)-net.men_max(0,owner))
    if extra>0:net.spend_men(0,extra,owner)
    var money=net.balance(0,owner)
    var men=net.men(0,owner)
    c.pressed.emit()
    print("JAEGER ORDER ",f.queue_paid," ",f.cycle_time()," ",c.why)
    expect(money-net.balance(0,owner)==330 and men-net.men(0,owner)==9,"payment")
    expect(is_equal_approx(f.cycle_time(),40.32),"training")
    expect(cmd.queue_state(tool).count==0 and j.rules.state(game,j.ID).count==1,"queue split")
    var click=InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_RIGHT
    click.pressed=true
    j.tick(1)
    c._gui_input(click)
    expect(f.queue.is_empty() and net.balance(0,owner)==money and net.men(0,owner)==men,"cancel")
    expect(cmd._buy_unit_now(tool,false,false),"accept rifle squad")
    # A fresh barracks may have fewer than 18 personnel available.
    net.credit_men(0,9,owner)
    c.pressed.emit()
    print("JAEGER MIX ",f.queue," ",f.queue_paid," ",net.men(0,owner)," ",cmd.queue_state(tool)," ",j.rules.state(game,j.ID))
    expect(cmd.queue_state(tool).count==1 and j.rules.state(game,j.ID).count==1,"mixed queue")
    cmd.cancel_unit(tool)
    print("JAEGER CANCEL ",f.queue_paid," ",net.men(0,owner))
    expect(f.queue.size()==1 and f.queue_paid[0].x==330,"native cancellation preserves Jäger")
    # Six- and nine-person custom orders use different native slots.
    net.credit_men(0,6,owner)
    pg.card.pressed.emit()
    expect(cmd.queue_state(CommandLayer.Tool.SQ_SAPPERS).count==0 and cmd.queue_state(tool).count==0,"native counts")
    expect(f.queue.size()==2 and f.queue[0]==j.slot and f.queue[1]==pg.slot,"preserve both training slots")
    net.credit_men(0,9,owner)
    expect(cmd._buy_unit_now(tool,false,false),"second rifle order")
    var original=SquadCards.def(0).men_i
    var prev=game.soldiers.size()
    f.tick(f.cycle_time()+0.1)
    var squad=game.squads.back()
    var soldiers=game.soldiers.slice(prev)
    var kinds=soldiers.map(func(s):return s.cls.kind)
    print("JAEGER DELIVERY ",kinds," ",squad.get_meta("made_kinds",[]))
    expect(is_same(original,SquadCards.def(0).men_i),"restored native roster")
    expect(kinds==j.roster and soldiers.all(func(s):return s.force==owner),"roster/owner")
    prev=game.soldiers.size()
    f.tick(f.cycle_time()+0.1)
    var grenadiers=game.soldiers.slice(prev)
    expect(grenadiers.size()==6 and pg.artwork.matches_squad(game.squads.back(),false),"Panzergrenadiere delivery")
    prev=game.soldiers.size()
    f.tick(f.cycle_time()+0.1)
    var regular=game.soldiers.slice(prev)
    expect(regular.size()==9 and regular.filter(func(s):return s.cls.kind==SoldierClass.Kind.RIFLEMAN).size()==6,"regular group")
    cmd.select_squad(squad,false,false)
    await get_tree().create_timer(1).timeout
    var u=bw.active.uniform
    for s in soldiers:
        var id=s.get_instance_id()
        expect(u.rigs.has(id),"uniform")
        match s.cls.kind:
            SoldierClass.Kind.RIFLEMAN:expect(u.rifles.has(id) and s.cls.damage==15,"G36")
            SoldierClass.Kind.LMG:expect(u.gunners.has(id) and is_equal_approx(s.cls.damage,11.2),"MG3")
            SoldierClass.Kind.MARKSMAN:
                print("JAEGER MARKSMAN ",[s.ammo,s.spare_mags,s.grenades,s.cls.damage,s.cls.sound_stem,u.snipers.has(id)])
                expect(u.snipers.has(id) and s.cls.damage==58 and s.ammo==5 and s.spare_mags==8 and s.cls.sound_stem=="shot_marksman","G28")
            SoldierClass.Kind.ROCKET:expect(s.rockets==4 and u.pzf_slots.values().any(func(r):return s.is_ancestor_of(r.part)),"PzF3")
    for s in regular:
        var launcher=u.pzf_slots.values().any(func(r):return s.is_ancestor_of(r.part))
        expect(launcher==(s.cls.kind==SoldierClass.Kind.ROCKET),"rifle squad Panzerfaust")
    for s in grenadiers:
        if s.cls.kind==SoldierClass.Kind.ROCKET:
            expect(u.pzf_slots.values().any(func(r):return s.is_ancestor_of(r.part)),"keep grenadier launchers")
    var hud=cmd._unit_marks
    hud._refresh()
    j.sync_marks(cmd)
    print("JAEGER MARKS ",hud.ours.map(func(e):return [e.fig,e.sq==squad,e.kind]))
    expect(hud.ours.any(func(e):return e.sq==squad and e.fig==j.FIG and UnitFigures.texture(e.faction,e.fig,e.kind)==j.mark),"map symbol")
    expect(not hud.ours.any(func(e):return e.sq!=squad and e.fig==j.FIG),"other symbols")
    j.sync_marks(cmd,true)
    expect(not hud.ours.any(func(e):return e.fig==j.FIG),"restore mark")
    if not failed:print("JAEGER_OK")
    get_tree().quit(1 if failed else 0)

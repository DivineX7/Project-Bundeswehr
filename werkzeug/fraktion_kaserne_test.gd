# Run from a separate DefiladeSE test mod with --headless --bw-check.
extends Node
var bw
var game
var failed=false

func expect(ok,what):
    if not ok:
        failed=true
        print("BARRACKS FAIL ",what)

func roster_positions(roster):
    roster._rebuild()
    var positions={}
    for item in roster._items:
        if item.visible:positions[item.e.id]=item.position
    return positions

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    process_mode=Node.PROCESS_MODE_ALWAYS
    process_priority=1800
    game=api.get_game()
    bw=api.get_se().get_node("Mod_bw_fraktion")
    get_tree().create_timer(300,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred()

func open_infantry(bar):
    bar._select_category(RtsSidebar.CAT_INFANTRY)
    bar._refresh(true)
    # A headless game hides the production panel. Force a real layout pass.
    for i in 12:
        bar._ui_root.show()
        await get_tree().process_frame
    bar._ui_root.show()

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
    print("BARRACKS match ready")
    get_tree().paused=false
    await get_tree().create_timer(2,true,false,true).timeout
    var cmd=game.command
    var bar=cmd._rts_sidebar
    bar._select_category(RtsSidebar.CAT_INFANTRY)
    await get_tree().create_timer(1,true,false,true).timeout
    bar._refresh(true)
    await get_tree().create_timer(.6,true,false,true).timeout
    var hud=cmd._unit_marks
    var net=game.supply
    var owner=cmd.force
    var at=cmd._nearest_own_base()+Vector3(26,0,10)
    var f=Facility.new()
    net.add_child(f)
    f.host=Facility.host_for(game,at,0,Facility.NEAR_BASE,owner)
    f.setup(game,net,0,Facility.Kind.BARRACKS,at)
    net.facilities.append(f)
    if not f.produced.is_connected(net._on_produced):f.produced.connect(net._on_produced)
    f.built=true
    f.force=owner
    await get_tree().create_timer(1,true,false,true).timeout
    var groups=bw.active.barracks_cards
    print("BARRACKS facility ready")
    await open_infantry(bar)
    var scroll=bar._grid.get_parent()
    print("BARRACKS grid ",bar._grid.size," viewport ",scroll.size)
    expect(bar._grid.get_child_count()==12+groups.size(),"roster")
    for tile in bar._grid.get_children():
        expect(tile.get_rect().has_area() and scroll.get_global_rect().encloses(tile.get_global_rect()),"clipped "+tile.label)
        expect(not tile.has_node("GuardMark") and not tile.has_node("SquadMark"),"overlapping price "+tile.label)
    for t in [CommandLayer.Tool.SQ_SUPPORT,CommandLayer.Tool.SQ_ATGM]:
        net.credit_men(0,6,owner)
        await open_infantry(bar)
        var tile=bar._cards[t]
        print("BARRACKS click ",tile.label)
        mouse(tile,MOUSE_BUTTON_LEFT)
        expect(f.queue.size()==1 and f.queue[0]==SquadCards.unit_of(SquadCards.index_of_tool(t)),tile.label+" purchase")
        cmd.cancel_unit(t)
    bar._select_category(RtsSidebar.CAT_VEHICLES)
    await get_tree().create_timer(.6,true,false,true).timeout
    expect(bw.active.barracks_hud.scroll==null,"restore vehicle layout")
    var squads={}
    for group in groups.values():
        var extra=ceili(net.men(0,owner)-net.men_max(0,owner))
        if extra>0:net.spend_men(0,extra,owner)
        if net.men(0,owner)<group.SIZE:net.credit_men(0,group.SIZE,owner)
        await open_infantry(bar)
        group.tick(1)
        var money=net.balance(0,owner)
        var men=net.men(0,owner)
        print("BARRACKS order ",group.ID," ",money," ",men)
        mouse(group.card,MOUSE_BUTTON_LEFT)
        print("BARRACKS paid ",f.queue_paid)
        expect(f.queue_paid.size()==1 and f.queue_paid[0]==Vector2(group.PRICE,group.SIZE),group.ID+" price")
        group.tick(1)
        mouse(group.card,MOUSE_BUTTON_RIGHT)
        print("BARRACKS refund ",net.balance(0,owner)," ",net.men(0,owner))
        expect(f.queue.is_empty() and money==net.balance(0,owner) and is_equal_approx(men,net.men(0,owner)),group.ID+" refund")
        group.tick(1)
        mouse(group.card,MOUSE_BUTTON_LEFT)
        f.tick(9)
        group.tick(1)
        bar._refresh_cards()
        var t=group.native_tool
        var native=bar._cards[t]
        var state=group.rules.state(game,group.ID)
        print("BARRACKS progress ",state," native ",bar._queue_state(t))
        expect(group.card.running and state.progress>0 and group.card.queued_count==1,group.ID+" progress")
        expect(native.queued_count==0 and not native.running and bar._queue_state(t).count==0,group.ID+" duplicate progress")
        net.credit_men(0,group.SIZE,owner)
        expect(cmd._buy_unit_now(t,false,false),"accept native order")
        group.tick(1)
        bar._refresh_cards()
        native=bar._cards[t]
        print("BARRACKS mixed ",f.queue_paid," ",bar._queue_state(t))
        expect(native.queued_count==1 and not bar._queue_state(t).front and group.card.running,group.ID+" mixed")
        cmd.cancel_unit(t)
        expect(f.queue_paid.size()==1 and f.queue_paid[0]==Vector2(group.PRICE,group.SIZE),group.ID+" cancel standard order")
        f.tick(f.cycle_time()+0.1)
        var squad=game.squads.back()
        squads[group.ID]=squad
        expect(squad.members.map(func(b):return b.body.cls.kind)==group.roster,group.ID+" delivery")
        print("BARRACKS ",group.ID," delivered ",squad.members.size())
    await get_tree().create_timer(.6,true,false,true).timeout
    # A roster rebuild may run on either side of the faction tick.
    for world in [false,true]:
        hud._refresh(world)
        var before=roster_positions(cmd._unit_roster)
        for group in groups.values():
            expect(hud.ours.any(func(e):return e.sq==squads[group.ID] and e.fig==group.FIG and before.has(e.id)),group.ID+" missing before faction tick")
            group.sync_marks(cmd)
        expect(before==roster_positions(cmd._unit_roster),"squad cards moved after faction tick")
    for scale in [1.0,1.5]:
        hud._bake(scale)
        var view=hud._vp
        var painter=view.get_child(0)
        var script=hud.get_script()
        var cells=[]
        for group in groups.values():
            var key=script.fig_key(Faction.Kind.BLUE,group.FIG,-1)
            expect(hud.ours.any(func(e):return e.sq==squads[group.ID] and e.fig==group.FIG),group.ID+" marker")
            if not painter.cells.has(key) or not painter.figs.has(key):
                expect(false,group.ID+" missing from sheet")
                continue
            var rect=painter.cells[key]
            expect(Rect2(Vector2.ZERO,view.size).encloses(rect),group.ID+" clipped marker")
            expect(painter.figs[key].get_image().get_used_rect().has_area(),group.ID+" empty marker")
            if group.ID=="bw_jaegergruppe":
                var badge=painter.figs[key].get_image()
                var center=badge.get_pixel(badge.get_width()/2,badge.get_height()/2)
                var bounds=badge.get_used_rect()
                expect(bounds.size.x<badge.get_width()*0.7 and absf(bounds.get_center().x-badge.get_width()*0.5)<=1.5,"single centered Jäger leaf")
                expect(center.a>0.8 and center.r>0.9 and center.g>0.9 and center.b>0.9,"white Jäger leaf")
            for other in cells:expect(not rect.intersects(other),"overlapping symbols")
            cells.append(rect)
        print("BARRACKS atlas ",scale," ",cells)
        await get_tree().process_frame
    if not failed:print("BARRACKS_OK")
    get_tree().quit(1 if failed else 0)

func mouse(c,button):
    var pos=c.get_global_rect().get_center()
    var motion=InputEventMouseMotion.new()
    motion.position=pos
    motion.global_position=pos
    get_viewport().push_input(motion,true)
    var hovered=get_viewport().gui_get_hovered_control()
    expect(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"unreachable "+c.label)
    if hovered!=c and (not hovered or not c.is_ancestor_of(hovered)):return
    for down in [true,false]:
        var click=InputEventMouseButton.new()
        click.button_index=button
        click.pressed=down
        click.position=pos
        click.global_position=pos
        get_viewport().push_input(click,true)

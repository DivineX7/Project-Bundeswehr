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
            if c.card.tool==CommandLayer.Tool.ROCKET:
                if c.card.name!="PANZERFAUST 3" or c.tooltip_text!="Panzerfaust 3":return false
            elif c.card.tool!=sandbox.RIFLE and c.card.name!=r.base.name:return false
            if c.tooltip_text.is_empty() or c.tooltip_text!=sandbox.infantry.note(c.card):return false
            if c.card.tool==sandbox.RIFLE and c.tooltip_text!="Rifleman":return false
            match c.card.get("squad"):
                "rifles":
                    if c.tooltip_text!="6x Rifleman · Panzerfaust 3 · Medic · Support":return false
                "atgm":
                    if c.tooltip_text!="Rifleman · ATGM · Ammo Bearer":return false
                "snipers":
                    if c.tooltip_text!="Sniper · Spotter":return false
        elif r or c.tex!=c._pic.tex:
            return false
        pictures[c.tex] = true
    print("SANDBOX infantry cards=",pictures.size()," Flecktarn=",active)
    return pictures.size()==expected

func check_picker(sb,side,selected):
    var picker=sb.picker
    var tab=picker._tabs[side]
    var entry=sb.tabs[tab]
    if tab.bundeswehr!=selected or entry.line.visible!=selected:return false
    if entry.bw.text!="BUNDESWEHR" or sb.chosen.has(side)!=selected:return false
    if picker.battle.factions[side]!=Faction.Kind.BLUE:return false
    if tab._spans()[-1].x+tab._spans()[-1].y>entry.bw.position.x:return false
    var cards=picker._cards[side].duplicate()
    if selected:
        if not sb.wiesel.pairs.has(side) or not sb.infantry.pages.has(side):return false
        cards.append_array(sb.wiesel.pairs[side].tiles.values())
        var extra=sb.infantry.pages[side].tiles
        if extra.keys()!=sb.infantry.groups.keys():return false
        cards.append_array(extra.values())
    elif sb.wiesel.pairs.has(side) or sb.infantry.pages.has(side):return false
    var areas=[]
    var bounds=tab.get_global_rect()
    for tile in cards:
        var area=tile.get_global_rect()
        if not tile.is_visible_in_tree() or not area.has_area() or area.position.x<bounds.position.x-1 or area.end.x>bounds.end.x+1:
            print("SANDBOX outside panel ",side," ",tile.card.name," ",area," ",bounds)
            return false
        for previous in areas:
            if area.intersects(previous):return false
        areas.append(area)
    print("SANDBOX layout ",side," BW=",selected," tiles=",areas.size())
    return true

func check_orders(sb,side):
    var page=sb.infantry.pages[side]
    var picker=sb.picker
    var n=0
    var click=InputEventMouseButton.new()
    click.pressed=true
    for group in sb.infantry.groups.values():
        var tile=page.tiles[group.ID]
        if not tile._pic.tex or tile.card.men!=group.SIZE:return false
        click.button_index=MOUSE_BUTTON_LEFT
        tile._gui_input(click)
        tile._gui_input(click)
        click.button_index=MOUSE_BUTTON_RIGHT
        tile._gui_input(click)
        n+=group.SIZE
        if picker.battle.men(side)!=n or page.battle.count(side,tile.card)!=1:return false
        if page.battle.count(side,page.anchor.card)!=0:return false
    print("SANDBOX selected ",side," ",page.battle.orders," personnel ",n)
    return true

func check_presets(sb,tray):
    var presets=sb.infantry.presets
    if presets.keys()!=sb.infantry.groups.keys():return false
    for id in presets:
        var tile=presets[id]
        if not tile.is_visible_in_tree() or not tile._pic.tex:return false
        if not tray.get_global_rect().encloses(tile.get_global_rect()):return false
        for other in tray._cards+presets.values():
            if other!=tile and other.visible and other.get_rect().intersects(tile.get_rect()):return false
        if tray.sandbox.hand.left_of(tray.sandbox.side,tile.card)<1:return false
        var click=InputEventMouseButton.new()
        click.pressed=true
        click.button_index=MOUSE_BUTTON_LEFT
        tile._gui_input(click)
        if tray.sandbox.tool.get("preset",{}).get("bw_id")!=id or not tile.armed():return false
    return true

func check_squads(game,groups):
    for side in 2:
        for group in groups.values():
            var matches=game.squads.filter(func(s):return s.team==side and s.get_meta(&"bw_squad","")==group.ID)
            if matches.size()!=1 or matches[0].members.map(func(b):return b.body.cls.kind)!=group.roster:
                print("SANDBOX missing or wrong ",side," ",group.ID)
                return false
    return true

func check_defaults(sb,side):
    var picker=sb.picker
    var pair=sb.wiesel.pairs[side]
    var page=sb.infantry.pages[side]
    for tile in page.tiles.values():
        if page.battle.count(side,tile.card)!=3:return false
    for tile in pair.tiles.values():
        if pair.battle.count(side,tile.card)!=3:return false
    var rockets=picker._cards[side].filter(func(c):return c.card.tool==CommandLayer.Tool.GRAD)
    if rockets.size()!=1 or picker.battle.count(side,rockets[0].card)!=3:return false
    if picker.battle.men(side)!=63 or picker.battle.hulls(side)!=9:return false
    picker._on_clear(side)
    sb.tabs[picker._tabs[side]].bw.pressed.emit()
    return picker.battle.men(side)==0 and picker.battle.hulls(side)==0

func check_manual(root,tray):
    var panel=root.sandbox.wiesel
    var sb=tray.sandbox
    var side=sb.side
    if side!=0 or panel.carriers.size()!=2 or not is_instance_valid(panel.origin):return false
    var cards=[panel.origin,panel.carriers.bw_wiesel_mk20,panel.carriers.bw_wiesel_tow]
    var labels=["Marder 1A3","Wiesel 1 MK20","Wiesel 1 TOW"]
    var expected=[1,2,1]
    var counts=func():return cards.map(func(c):return sb.hand.left_of(side,c.card))
    var plan=sb.hand.carriers[side]
    sb.hand.carriers.erase(side)
    var marder_only=counts.call()
    sb.hand.carriers[side]=plan
    if marder_only!=[4,0,0]:return false
    print("MANUAL cards ",counts.call()," expected ",expected)
    if counts.call()!=expected:return false
    for tile in cards:
        if not tile.is_visible_in_tree() or not tile._pic.tex or tile.get_rect().end.y>tray._goal_y:return false
        if not tray.get_global_rect().encloses(tile.get_global_rect()):return false
        for other in tray._cards+panel.carriers.values():
            if other!=tile and other.visible and other.get_rect().intersects(tile.get_rect()):return false
    var click=InputEventMouseButton.new()
    click.pressed=true
    click.button_index=MOUSE_BUTTON_LEFT
    var placed=[]
    # TOW first, while both the Marder and the cannon variant are available.
    for i in [2,1,0,1]:
        var tile=cards[i]
        tile._gui_input(click)
        if not tile.armed() or cards.filter(func(c):return c.armed()).size()!=1:return false
        var card=sb.tool.get("card",{})
        if card!=tile.card:return false
        var made=sb.hand.drop(side,card,Vector3(placed.size()*25,0,0),1)
        if made.size()!=1:return false
        placed.append(made[0])
        root.active._scan()
        expected[i]-=1
        print("MANUAL ",made[0].label()," left ",counts.call()," native ",sb.hand.left_hulls(side))
        if made[0].label()!=labels[i] or counts.call()!=expected or sb.hand.left_hulls(side)!=expected.reduce(func(a,b):return a+b):return false
        if expected[i]==0 and not sb.hand.drop(side,card,Vector3.ZERO,1).is_empty():return false
    sb.hand.remove([placed.pop_front()])
    if counts.call()!=[0,0,1]:return false
    sb.hand.remove(placed)
    sb.arm({})
    print("MANUAL removed ",counts.call())
    return counts.call()==[1,2,1]

func check():
    var tree = get_tree()
    tree.create_timer(320,true,false,true).timeout.connect(tree.quit.bind(2))
    var root = api.get_se().get_node("Mod_bw_fraktion")
    var units = root.sandbox.wiesel
    var game = api.get_game()
    game.tester_menu.open_auto()
    await tree.create_timer(0.6).timeout
    var picker = root.sandbox.picker
    for side in 2:
        picker.set_faction(side,Faction.Kind.BLUE)
        picker._on_clear(side)
        root.sandbox.tabs[picker._tabs[side]].bw.pressed.emit()
    await tree.create_timer(0.6).timeout
    for side in 2:
        if not check_defaults(root.sandbox,side):
            print("SANDBOX default or clear failed ",side)
            tree.quit(1)
            return
    if not check_orders(root.sandbox,0):
        tree.quit(1)
        return
    var blue=InputEventMouseButton.new()
    blue.button_index=MOUSE_BUTTON_LEFT
    blue.pressed=true
    blue.position=Vector2(picker._tabs[0]._spans()[0].x+2,10)
    picker._tabs[0].gui_input.emit(blue)
    await tree.create_timer(.4).timeout
    if picker.battle.men(0) or not check_picker(root.sandbox,0,false) or not check_picker(root.sandbox,1,true) or not check_troops(root.sandbox,picker._cards[0],false) or not check_troops(root.sandbox,picker._cards[1],true):
        tree.quit(1)
        return
    root.sandbox.tabs[picker._tabs[0]].bw.pressed.emit()
    await tree.create_timer(0.6).timeout
    for side in 2:
        if not check_picker(root.sandbox,side,true) or not check_troops(root.sandbox,picker._cards[side],true) or not check_orders(root.sandbox,side):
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
    picker.battle.set_ground(AutoBattle.Map.WINTER,0)
    picker._start(false)
    while not game.sandbox or not api.is_in_match():
        await tree.create_timer(0.4).timeout
    await tree.create_timer(1).timeout
    var tray = game.sandbox._tray
    for side in 2:
        var army=game.cfg.sandbox_armies[side]
        var original=root.sandbox.infantry.originals.get(side)
        if not original or army.to_dict()!=original.to_dict():
            print("SANDBOX advertised army changed ",side)
            tree.quit(1)
            return
    # Deployment also offers whole squads alongside individual troops.
    if not is_instance_valid(tray) or not check_troops(root.sandbox,tray._cards,true,22) or not check_presets(root.sandbox,tray):
        tree.quit(1)
        return
    if Game.TEAM_NAME[0]!="BUNDESWEHR" or Game.TEAM_NAME[1]!="BUNDESWEHR" or not check_manual(root,tray):
        print("SANDBOX manual placement failed")
        tree.quit(1)
        return
    await tree.create_timer(.3).timeout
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
    var jet = game.sandbox.get("_jet_card")
    if is_instance_valid(jet) and jet.visible:
        print("SANDBOX gun strike card still visible")
        ok=false
    ok=ok and check_squads(game,root.active.barracks_cards)
    if game.sandbox.general:
        for side in game.sandbox.general.sides.values():
            for id in root.active.barracks_cards:
                if not side.squads.any(func(s):return s.get_meta(&"bw_squad","")==id):
                    print("SANDBOX missing AI assignment ",side.team," ",id)
                    ok=false
    print("SANDBOX ",ok," Wiesel ",wiesel," Marder ",marder," TOW ",tow_counts)
    tree.quit(0 if ok else 1)

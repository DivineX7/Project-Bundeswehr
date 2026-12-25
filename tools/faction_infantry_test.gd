# Isolated DefiladeSE test. Exercise the faction session, not the standalone mod.
extends Node

var game
var bw
var failures := 0

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    process_mode = Node.PROCESS_MODE_ALWAYS
    game = api.get_game()
    bw = api.get_se().get_node("Mod_bw_fraktion")
    get_tree().create_timer(300,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred()

func expect(ok, message):
    if not ok:
        failures += 1
        print("BW_INFANTRY_FAIL ",message)

func check_mg3(session, s):
    var base = session.kits_by_id[s.get_instance_id()].base
    var previous = session.profiles.make_kit(base,false)
    var kit = s.cls
    expect(is_equal_approx(kit.fire_interval,0.05),"MG3 cadence")
    expect(is_equal_approx(kit.damage/kit.fire_interval,previous.damage/previous.fire_interval),"MG3 ground DPS")
    expect(is_equal_approx(kit.air_damage/kit.fire_interval,previous.air_damage/previous.fire_interval),"MG3 air DPS")
    for key in ["burst_lo","burst_hi","mag_size","mags","reload_time","spread","suppression_weight"]:
        expect(kit.get(key)==previous.get(key),"MG3 changed "+key)
    print("BW_INFANTRY MG3 interval=",kit.fire_interval," damage=",kit.damage," DPS=",kit.damage/kit.fire_interval)

func check_g36(session, rifle, at):
    var u = session.uniform
    var state = u.rifles.get(rifle.get_instance_id())
    expect(state and u.g36_samples.size()==2,"G36 sound bank")
    if not state or u.g36_samples.size()!=2:return
    var kit = rifle.cls
    var stats = [kit.damage,kit.fire_interval,kit.mag_size,kit.reload_time,rifle.ammo]
    var enabled = game.audio.enabled
    game.audio.enabled = true
    for i in 2:
        expect(game.audio.gunfire.shot(rifle,at,Game.Sfx.SHOT,0),"G36 sound not handled")
        expect(state.voices.size()>0 and state.voices.back().stream==u.g36_samples[i],"wrong G36 sample")
    # Test the actual game event. The parked mixer does not receive live updates.
    var before = state.voices.size()
    var callback = u.mg3_router.bw_callback
    var calls = []
    u.mg3_router.bw_callback = func(source,origin):
        calls.append(source)
        return callback.call(source,origin)
    game.on_sound(rifle,at,Game.Sfx.RELOAD)
    game.audio.gunfire.shot(rifle,at,Game.Sfx.RELOAD,0)
    u.mg3_router.bw_callback = callback
    expect(calls.is_empty(),"reload reached weapon sound callback")
    expect(state.sequence==0 and state.voices.size()==before,"reload played G36 gunfire")
    print("G36 reload weapon calls=",calls.size())
    game.audio.enabled = false
    expect(game.audio.gunfire.shot(rifle,at,Game.Sfx.SHOT,0) and state.sequence==0,"G36 mute")
    game.audio.enabled = enabled
    expect(stats==[kit.damage,kit.fire_interval,kit.mag_size,kit.reload_time,rifle.ammo],"G36 ammo or profile changed")
    print("G36 rifles=",u.rifles.size()," samples=",u.g36_samples.size()," stats=",stats)

func check_cards(session):
    var bar = game.command._rts_sidebar
    var u = session.uniform
    for cycle in 2:
        bar._select_category(RtsSidebar.CAT_INFANTRY)
        await get_tree().create_timer(0.7).timeout
        var pictures = {}
        for tile in bar._grid.get_children():
            var pic = tile.get("_image")
            var group=session.barracks_cards.get(str(tile.name))
            if group and tile==group.card:
                expect(pic.texture==group.portrait and tile.texture==pic.texture,group.ID+" portrait")
                pictures[pic.texture]=true
                continue
            var state = u.pictures.get(pic)
            expect(state and state.icon and state.icon!=state.stock,"missing Flecktarn on "+str(tile.tool))
            if not state or not state.icon:continue
            expect(pic.texture==state.icon and tile.texture==state.icon,"card texture "+str(tile.tool))
            expect(state.icon.get_size()==state.stock.get_size(),"card size "+str(tile.tool))
            pictures[state.icon] = true
        expect(pictures.size()==12+session.barracks_cards.size(),"distinct infantry portraits")
        var squad = bar._cards[CommandLayer.Tool.SQ_RIFLES]
        var sf = bar._cards[CommandLayer.Tool.SQ_SF]
        expect(squad.label=="SCHÜTZENGRUPPE","rifle squad label")
        expect(sf.label=="FALLSCHIRMJÄGER","special forces label")
        expect(squad.tooltip_text.get_slice("\n",0)=="6x Rifleman · Panzerfaust 3 · Medic · Support","rifle squad equipment")
        expect(sf.tooltip_text.get_slice("\n",0)=="Rifleman · MG3 · Sniper · Panzerfaust 3 · Drone Operator","special forces equipment")
        for group in session.barracks_cards.values():
            expect(group.card.tooltip_text.get_slice("\n",0)==group.note,"squad equipment "+group.ID)
        expect(bar._cards[CommandLayer.Tool.SQ_SUPPORT].label=="SUPPORT SQUAD","support squad label")
        var saved = u.pictures.duplicate()
        session._infantry_cards(null)
        expect(squad.label=="RIFLE SQUAD","restore rifle squad label")
        expect(sf.label=="SPECIAL FORCES","restore special forces label")
        for pic in saved:
            var state = saved[pic]
            expect(pic.texture==state.stock and state.tile.texture==state.stock and pic.material==state.original,"restore original card")
        session._infantry_cards(bar)
        print("BW_INFANTRY cards=",pictures.size()," cycle=",cycle)
        bar._select_category(RtsSidebar.CAT_VEHICLES)
        await get_tree().create_timer(0.5).timeout
        expect(u.pictures.is_empty(),"infantry art leaked into vehicle tab")
        var jet = CommandLayer.Tool.SU35
        expect(not bar._cards.has(jet) and not game.command.tool_available(jet),"gun strike in vehicle shop")
        expect(not game.command.ring_items().any(func(item):return item.get("tool")==jet),"gun strike in command ring")
        expect(jet not in session.catalog.ai and not session.catalog.prices.has(jet),"gun strike in AI or prices")
        game.command._begin_jet()
        expect(not game.command.jet_aiming(),"gun strike shortcut")

func check_start_mg(session):
    var u = session.uniform
    var teams = []
    for squad in game.squads:
        if squad.members.size()!=3:continue
        var kinds = squad.members.map(func(b):return b.body.cls.kind)
        if SoldierClass.Kind.LMG not in kinds or SoldierClass.Kind.MANPADS not in kinds:continue
        var index = kinds.find(SoldierClass.Kind.ROCKET)
        if index<0:continue
        teams.append(squad.team)
        var soldier = squad.members[index].body
        var tube = soldier.find_child("Launcher",true,false)
        expect(soldier.rockets==4,"starting AT ammunition")
        if squad.team==0:
            expect(tube and tube.mesh==u.pzf_meshes.get(&"Launcher"),"starting Panzerfaust 3")
            expect(u.reserve_slots.values().filter(func(r):return soldier.is_ancestor_of(r[0])).size()==3,"starting reserves")
            expect(not session.barracks_cards.bw_panzergrenadiere.artwork.matches_squad(squad,false),"starting team is not Panzergrenadiere")
            # Simulate the loss of the MG gunner for one scan only.
            var mg = kinds.find(SoldierClass.Kind.LMG)
            var gunner = squad.members.pop_at(mg)
            session._scan()
            squad.members.insert(mg,gunner)
            expect(tube and tube.mesh==u.pzf_meshes.get(&"Launcher"),"keep Panzerfaust after casualty")
        else:
            expect(tube and tube.mesh.resource_path.begins_with("res://Assets/models/rpg7.glb::"),"opposing RPG")
    expect(teams.count(0)==1 and teams.count(1)==1,"both starting MG teams")

func check():
    var cfg = MatchConfig.new()
    cfg.mode = MatchConfig.Mode.RTS
    cfg.factions[0] = Faction.Kind.BLUE
    cfg.factions[1] = Faction.Kind.BLUE
    cfg.map_seed = 81752
    cfg.rts_enemy_general = false
    bw.pending = 0
    game._start_match(cfg)
    while not bw.active or not is_instance_valid(game.command) or not is_instance_valid(game.supply):
        await get_tree().create_timer(0.25).timeout
    get_tree().paused = false
    await get_tree().create_timer(2).timeout
    var session = bw.active
    var u = session.uniform
    check_start_mg(session)
    var standard = SoldierClass.make(SoldierClass.Kind.LMG)
    var portable = session.profiles.make_kit(standard,true)
    var mounted = session.profiles.make_kit(standard,false)
    expect(is_equal_approx(portable.damage,11.2) and is_equal_approx(portable.fire_interval,0.05),"standard MG3")
    expect(is_equal_approx(mounted.damage,16.8) and is_equal_approx(mounted.fire_interval,0.075),"mounted LMG")
    var coax = session.profiles.mg_kit()
    expect(is_equal_approx(coax.fire_interval,0.088) and is_equal_approx(coax.damage,21.0),"Marder MG3 changed")
    standard.damage = 18.0
    standard.fire_interval = 0.06
    var special = session.profiles.make_kit(standard,true)
    expect(is_equal_approx(special.damage,15.0) and is_equal_approx(special.fire_interval,0.05),"individual MG3")
    var at = game.command._nearest_own_base()+Vector3(26,0,10)
    for i in 11:
        var pos = at+Vector3(i*3,0,0)
        var squad = game.spawn_squad_card(0,pos,SquadCards.tool_of(i),pos)
        expect(is_instance_valid(squad), "missing squad "+str(i))
    await get_tree().create_timer(2).timeout
    var launchers = 0
    var count = 0
    var roles = {}
    var gunners = []
    var other = 0
    var other_gunner
    var rifle
    for s in game.soldiers:
        if not is_instance_valid(s) or s.dead or not s.cls:continue
        var id = s.get_instance_id()
        var rig = u.rigs.get(id)
        if s.team!=0:
            other += 1
            expect(not rig and not u.gunners.has(id) and not u.rifles.has(id),"other faction changed")
            if u.handheld_mg(s):other_gunner = s
            continue
        count += 1
        roles[s.cls.kind] = true
        var kind = SoldierClass.Kind.find_key(s.cls.kind)
        if s.cls.kind==SoldierClass.Kind.RIFLEMAN:rifle = s
        if s.cls.kind==SoldierClass.Kind.ROCKET:
            launchers += 1
            expect(u.pzf_slots.values().filter(func(r):return s.is_ancestor_of(r.part)).size()==2,"launcher and round "+str(id))
            expect(u.reserve_slots.values().filter(func(r):return s.is_ancestor_of(r[0])).size()==3,"reserves "+str(id))
        var dressed = rig and rig.clothes[0][0].get_active_material(0)==rig.clothes[0][2]
        expect(dressed, str(kind)+" missing Flecktarn")
        if rig:
            expect((rig.gun!=null)==(s.cls.kind==SoldierClass.Kind.RIFLEMAN),str(kind)+" unexpected G36")
            expect(u.rifles.has(id)==(s.cls.kind==SoldierClass.Kind.RIFLEMAN),str(kind)+" G36 audio scope")
        var mg = u.gunners.get(id)
        if s.cls.kind==SoldierClass.Kind.LMG and s.cls.foot_gunner and not s.cls.heavy_gun and not is_instance_valid(s.on_gun):
            expect(mg and mg.gun.mesh==u.mg3 and mg.mesh.resource_path.begins_with("res://Assets/models/pkm.glb::"),"missing handheld MG3")
            check_mg3(session,s)
            if mg:gunners.append(s)
        else:
            expect(not mg, str(kind)+" unexpected MG3")
    print("BW_INFANTRY checked=",count," dressed=",u.rigs.size()," roles=",roles.keys()," MG3=",gunners.size()," other=",other)
    expect(launchers>=5 and u.pzf_slots.size()==2*launchers and u.reserve_slots.size()==3*launchers,"all Bundeswehr launchers")
    expect(count>=46 and gunners.size()>=3 and roles.size()>=14 and other>0,"incomplete roster")
    expect(u.mg3_samples.size()==14 and u.mg3_router and game.audio.gunfire==u.mg3_router,"sound bank or mixer")
    if rifle and u.mg3_router:
        for id in u.gunners.keys():u._restore_mg3(id)
        u._ensure_audio()
        expect(u.mg3_router and game.audio.gunfire==u.mg3_router,"no sound without MG team")
        check_g36(session,rifle,at)
        session._scan()
    if not gunners.is_empty() and u.mg3_router:
        var s = gunners.front()
        var id = s.get_instance_id()
        var mg = u.gunners[id]
        var kit = s.cls
        var stats = [kit.damage,kit.fire_interval,kit.reload_time,kit.mag_size,kit.mags,kit.spread]
        var stock = u.mg3_original
        var enabled = game.audio.enabled
        game.audio.enabled = true
        for burst in 3:
            if burst:mg.last_shot = Time.get_ticks_msec()-500
            for i in [10,10,16][burst]:
                var index = (burst*3+i)%14
                expect(game.audio.gunfire.shot(s,at,Game.Sfx.SHOT,0),"shot not consumed")
                expect(mg.sequence==(index+1)%14 and not mg.voices.is_empty() and mg.voices.back().stream==u.mg3_samples[index],"wrong sample")
                expect(mg.voices.size()<=12 and is_equal_approx(u.mg3_samples[index].get_length(),0.551),"MG3 sample length or voice limit")
        game.audio.enabled = enabled
        session._scan()
        expect(s.cls==kit and mg.gun.mesh==u.mg3,"repeated scan changed kit or model")
        expect(stats==[kit.damage,kit.fire_interval,kit.reload_time,kit.mag_size,kit.mags,kit.spread],"LMG stats changed")
        var body = u.rigs[id].clothes[0]
        session.sides.clear()
        session._scan()
        expect(u.pzf_slots.is_empty() and u.reserve_slots.is_empty(),"restore all launchers and reserves")
        expect(mg.gun.mesh==mg.mesh and body[0].get_surface_override_material(0)==body[1],"restore model")
        expect(s.cls!=kit and not session.kits_by_id.has(id),"restore original gunner")
        expect(game.audio.gunfire==stock and u.gunners.is_empty() and u.rifles.is_empty() and u.rigs.is_empty(),"restore audio or faction")
        if other_gunner:
            session.sides.append(other_gunner.team)
            session._scan()
            var other_mg = u.gunners.get(other_gunner.get_instance_id())
            check_mg3(session,other_gunner)
            game.audio.enabled = true
            expect(other_mg and u.mg3_router and game.audio.gunfire.shot(other_gunner,at,Game.Sfx.SHOT,0) and other_mg.sequence==1,"MG3 on second team")
            expect(not u._mg3_shot(s,at),"non-Bundeswehr shot intercepted")
            game.audio.enabled = enabled
            session.sides.clear()
        session.sides.append(0)
        session._scan()
        expect(u.gunners.has(id) and u.rigs.has(id),"refit after faction change")
        check_mg3(session,s)
    # Exercise role changes for support roles absent from the squad cards.
    if rifle:
        var base = session.kits_by_id[rifle.get_instance_id()].base
        for kind in session.profiles.ROLES:
            if roles.has(kind):continue
            rifle.cls = SoldierClass.make(kind)
            session._fit(rifle)
            var rig = u.rigs.get(rifle.get_instance_id())
            expect(rig and rig.gun==null and rig.clothes[0][0].get_active_material(0)==rig.clothes[0][2],"role change "+str(kind))
            print("BW_INFANTRY role change ",SoldierClass.Kind.find_key(kind))
        rifle.cls = base
        session._fit(rifle)
    await check_cards(session)
    if failures==0:print("BW_INFANTRY_OK")
    get_tree().quit(0 if failures==0 else 1)

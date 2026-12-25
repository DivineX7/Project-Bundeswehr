extends Node

var failed := false

func _mod_init(api):
    if DisplayServer.get_name()!="headless" or not "--bw-check" in OS.get_cmdline_user_args():return
    process_mode = Node.PROCESS_MODE_ALWAYS
    get_tree().create_timer(310,true,false,true).timeout.connect(get_tree().quit.bind(2))
    check.call_deferred(api)

func expect(ok,what):
    if not ok:
        failed = true
        print("LEOPARD FAIL ",what)

func tank(g,team,at):
    var v = Vehicle.new()
    g.add_child(v)
    v.setup(g,Vehicle.Kind.LEOPARD,team,at,Vector3.FORWARD)
    return v

func check(api):
    var g = api.get_game()
    var bw = api.get_se().get_node("Mod_bw_fraktion")
    var cfg = MatchConfig.new()
    cfg.mode = MatchConfig.Mode.RTS
    cfg.factions[0] = Faction.Kind.BLUE
    cfg.factions[1] = Faction.Kind.BLUE
    cfg.map_seed = 81752
    cfg.rts_enemy_general = false
    bw.pending = 0
    g._start_match(cfg)
    while not bw.active or not is_instance_valid(g.command) or not is_instance_valid(g.supply):
        await get_tree().create_timer(0.25).timeout
    get_tree().paused = false
    await get_tree().create_timer(3).timeout
    var session = bw.active
    var at = g.command._nearest_own_base()+Vector3(26,0,10)
    var v = tank(g,0,at)
    var hp = v.hp
    var belt = v._mg_belt
    var mixer = g.audio.gunfire
    var enabled = g.audio.enabled
    g.audio.enabled = true
    session._fit(v)
    expect(v.hp==hp and v._mg_belt==belt,"vehicle stats changed")
    if not v.get("bw_sound"):
        print("LEOPARD FAIL missing audio")
        get_tree().quit(1)
        return
    var state = v.bw_sound
    expect(v.bw_clips.size()==14 and is_equal_approx(v.bw_clips[0].get_length(),0.601),"paired sample")
    expect(g.audio.gunfire==mixer,"infantry mixer replaced by vehicle")
    var pos = at+Vector3.FORWARD*23
    var squad = g.spawn_squad_card(1,pos,SquadCards.tool_of(0),pos)
    for i in 300:
        await get_tree().physics_frame
        if v._mg_rounds>=2:break
    # The match may still be paused. Allow the native, variable aiming delay
    # and two shots at normal physics intervals, even when the first target dies.
    if v._mg_rounds<2 and is_instance_valid(squad):
        var ticks = Engine.physics_ticks_per_second
        var remaining = 2*ticks
        for brain in squad.members:
            if not is_instance_valid(brain):continue
            var man = brain.body
            if not is_instance_valid(man) or man.team!=1 or man.dead:continue
            man.global_position=v.global_position+Vector3.FORWARD*15
            v._target=man
            v._mg_target=man
            while remaining>0 and v._mg_rounds<2 and is_instance_valid(man) and not man.dead:
                v._coax_tick(1.0/ticks,0.0)
                remaining-=1
            if v._mg_rounds>=2 or remaining==0:break
    print("LEOPARD shots=",v._mg_rounds," belt=",v._mg_belt," voices=",state.voices.size()," sequence=",state.sequence)
    expect(v._mg_rounds>=2 and v._mg_belt==belt-v._mg_rounds,"native shots and ammo")
    expect(not state.voices.is_empty() and state.last_shot>=0,"native shot audio")
    if state.start==0:expect(state.sequence==2*v._mg_rounds%14,"paired audio sequence")
    if not state.voices.is_empty():
        expect(state.voices.front().global_position.distance_to(v._coax_muzzle.global_position)<1.0,"muzzle position")
    var seq = state.sequence
    var other = tank(g,1,at+Vector3.RIGHT*160)
    session._fit(other)
    expect(other.get_script()==Vehicle and v.weapon_range()==other.weapon_range(),"WEST tank or range modified")
    var origin = v._coax_muzzle.global_position
    g.audio.enabled = false
    v._shoot_mg_at(origin,pos,4,70,Game.Sfx.HULL_COAX,3.0)
    g.audio.enabled = true
    v._shoot_mg_at(origin,pos,4,70,Game.Sfx.HULL_HMG)
    expect(state.sequence==seq,"mute or non-coaxial shot")
    var left = v._mg_belt
    session.fleet._remove(v.get_instance_id())
    expect(v.get_script()==Vehicle and v._mg_belt==left,"restore original vehicle")
    session._fit(v)
    expect(v.get("bw_sound") and v.bw_sound.sequence==0 and v._mg_belt==left,"refit")
    g.audio.enabled = enabled
    if not failed:print("LEOPARD_MG3_OK")
    get_tree().quit(1 if failed else 0)

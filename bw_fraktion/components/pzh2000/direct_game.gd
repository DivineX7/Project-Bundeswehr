extends RefCounted

func sight(v) -> float:
    return FogEyes.hull(v)

# Share the launcher's ammunition without issuing a fire mission.
func shoot(g,v,origin:Vector3,at:Vector3,bore:Vector3) -> bool:
    var velocity:Vector3 = GradRocket.solve(origin,at,asin(clampf(bore.y,-1.0,1.0)))
    if not velocity.is_finite() or velocity.is_zero_approx():
        return false
    var shell := HeavyArtilleryShell.new()
    if g.has_method("configure_shell"):
        g.configure_shell(shell)
    else:
        # A third-party launcher may have kept its stock script.
        shell.calibre = HowitzerLauncher.M119_CALIBRE
        shell.howitzer = true
    v.game.add_child(shell)
    shell.launch(v.game,v,v.team,origin,velocity)
    g.fired += 1
    g.last_shot = {"from":origin,"to":at,"vel":velocity,"ms":SimClock.ms(),"tof":HeavyArtilleryShell.paced_flight(velocity,origin.y-at.y)}
    g.rounds -= 1
    g._reload_left = g.round_gap()
    g._shot_fx(origin,bore)
    return true

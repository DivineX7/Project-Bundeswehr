extends RefCounted

func prepare():
    UnitFigures.texture(Faction.Kind.BLUE, &"artillery", Vehicle.Kind.ARTILLERY)

func on_ramp(v):
    if v.pit_state==Vehicle.PitState.NONE:return false
    if v._pit_step!=Vehicle.PitStep.STAGE:return true
    # Turn before the tractor starts reversing, leaving the approach path alone.
    return v.global_position.distance_squared_to(v.pit.stage_point(v.kind))<25.0

func cache():
    return UnitFigures._tex

func west():
    return Faction.Kind.BLUE

func artillery():
    return Vehicle.Kind.ARTILLERY

func artillery_tool():
    return CommandLayer.Tool.ARTILLERY

func shop_settings(team):
    if team < 0 or Game.faction_of(team) != Faction.Kind.BLUE:
        return null
    return RtsSettings.i()

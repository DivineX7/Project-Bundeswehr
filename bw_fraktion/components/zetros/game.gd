extends RefCounted

func west(team):
    return team >= 0 and Game.faction_of(team) == Faction.Kind.BLUE

func matches(v):
    return v.kind == Vehicle.Kind.TRUCK and west(v.team) and not Vehicle.OPEN_LORRY.is_open(v) and not v.has_meta(&"ctd_zil131_open_skin")

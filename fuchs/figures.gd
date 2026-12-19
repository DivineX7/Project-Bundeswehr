extends RefCounted

func ammo_tool():
    return CommandLayer.Tool.AMMO_TRUCK

func west(team):
    return team >= 0 and Game.faction_of(team) == Faction.Kind.BLUE

func ammo(v):
    return v.get("kind") == Vehicle.Kind.AMMO and west(v.team)

func marker_keys():
    var keys = [key()]
    for entry in UnitFigures._tex:
        if str(entry).begins_with("%d|" % Faction.Kind.BLUE) and str(entry).ends_with("|%d" % Vehicle.Kind.AMMO):
            keys.append(entry)
    return keys

func cache():
    return UnitFigures._tex

func key():
    return "%d|apc|%d" % [Faction.Kind.BLUE, Vehicle.Kind.APC]

func prepare():
    UnitFigures.texture(Faction.Kind.BLUE, &"apc", Vehicle.Kind.APC)

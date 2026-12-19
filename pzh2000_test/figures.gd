extends RefCounted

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

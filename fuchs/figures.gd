extends RefCounted

func cache():
    return UnitFigures._tex

func key():
    return "%d|apc|%d" % [Faction.Kind.BLUE, Vehicle.Kind.APC]

func prepare():
    UnitFigures.texture(Faction.Kind.BLUE, &"apc", Vehicle.Kind.APC)

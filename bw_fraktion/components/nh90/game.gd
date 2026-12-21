extends RefCounted

func tool(): return CommandLayer.Tool.BLACKHAWK
func west(): return Faction.Kind.BLUE

func badge_key():
    return "%d|blackhawk|%d" % [west(), Vehicle.Kind.BLACKHAWK]

func figures():
    # Populate the stock entry before saving it for reload / multiplayer.
    var original = UnitFigures.texture(west(), "blackhawk", Vehicle.Kind.BLACKHAWK)
    if not original or UnitFigures._tex.get(badge_key()) != original: return null
    return UnitFigures._tex

func matches(v):
    return v.get("kind") == Vehicle.Kind.BLACKHAWK and Game.faction_of(v.team) == Faction.Kind.BLUE

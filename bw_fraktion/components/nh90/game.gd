extends RefCounted

func matches(v):
    return v.get("kind") == Vehicle.Kind.BLACKHAWK and Game.faction_of(v.team) == Faction.Kind.BLUE

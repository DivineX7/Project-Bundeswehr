extends RefCounted

func west(team):
    return Game.faction_of(team) == Faction.Kind.BLUE

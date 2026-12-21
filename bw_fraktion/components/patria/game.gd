extends RefCounted

func tool():
    return CommandLayer.Tool.STRYKER

func matches(v):
    return v.get("kind") == Vehicle.Kind.STRYKER and Game.faction_of(v.team) == Faction.Kind.BLUE

func effects_bus() -> StringName:
    return MenuMusic.sfx_bus()

func figures():
    return UnitFigures._tex

func stryker_mark():
    return UnitFigures.texture(Faction.Kind.BLUE, "stryker", Vehicle.Kind.STRYKER)

func mark_key():
    return "%d|stryker|%d" % [Faction.Kind.BLUE, Vehicle.Kind.STRYKER]

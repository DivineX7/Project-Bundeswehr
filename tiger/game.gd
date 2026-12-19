extends RefCounted

func apache():
    return Vehicle.Kind.APACHE

func figures():
    UnitFigures.texture(Faction.Kind.BLUE, &"apache", Vehicle.Kind.APACHE)
    return UnitFigures._tex

func figure_key():
    return "%d|apache|%d" % [Faction.Kind.BLUE, Vehicle.Kind.APACHE]

func costs():
    return RtsSettings.i().tool_cost

func tool():
    return CommandLayer.TOOL_UNIT.find(Vehicle.Kind.APACHE)

func heavy():
    var donor := Vehicle.new()
    donor.kind = Vehicle.Kind.MAXXPRO
    donor._mg_setup()
    var kit = donor._make_mg_class()
    donor.free()
    return kit

func cannon(node):
    return node is CannonShell

func hmg_sound():
    return Game.Sfx.HULL_HMG

extends RefCounted

func tool(): return CommandLayer.Tool.MAXXPRO

func matches(v):
    return v.kind == Vehicle.Kind.MAXXPRO and Game.faction_of(v.team) == Faction.Kind.BLUE

# UnitRoster and UnitMarks share this cache, separate from purchase photos.
var stock_mark
var active_mark

func sync_mark(mark):
    var cache = UnitFigures._tex
    if not cache is Dictionary: return
    var key = "%d|maxxpro|%d" % [Faction.Kind.BLUE, Vehicle.Kind.MAXXPRO]
    if mark == null:
        if active_mark and cache.get(key) == active_mark:
            cache[key] = stock_mark
        active_mark = null
        stock_mark = null
        return
    if cache.get(key) == mark: return
    var original = UnitFigures.texture(Faction.Kind.BLUE, "maxxpro", Vehicle.Kind.MAXXPRO)
    if not original or cache.get(key) != original: return
    stock_mark = original
    active_mark = mark
    cache[key] = mark

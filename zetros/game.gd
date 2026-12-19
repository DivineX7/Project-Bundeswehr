extends RefCounted

func tool(): return CommandLayer.Tool.TRUCK

func west(team):
    return team >= 0 and Game.faction_of(team) == Faction.Kind.BLUE

func matches(v):
    return v.kind == Vehicle.Kind.TRUCK and west(v.team) and not Vehicle.OPEN_LORRY.is_open(v) and not v.has_meta(&"ctd_zil131_open_skin")
# UnitRoster and UnitMarks share this cache, separate from purchase photos.
var stock_mark
var active_mark

func sync_mark(mark):
    var cache = UnitFigures._tex
    if not cache is Dictionary: return
    var key = "%d|truck|%d" % [Faction.Kind.BLUE, Vehicle.Kind.TRUCK]
    if mark == null:
        if active_mark and cache.get(key) == active_mark:
            cache[key] = stock_mark
        active_mark = null
        stock_mark = null
        return
    if cache.get(key) == mark: return
    var original = UnitFigures.texture(Faction.Kind.BLUE, "truck", Vehicle.Kind.TRUCK)
    if not original or cache.get(key) != original: return
    stock_mark = original
    active_mark = mark
    cache[key] = mark

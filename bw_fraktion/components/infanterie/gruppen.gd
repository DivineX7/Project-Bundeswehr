extends RefCounted

# Stable wire order after the two Wiesel variants and the original guard.
# Append new squad files here. Both UIs and the multiplayer order channel
# consume this list. Each definition supplies its roster, photo and symbol.
const FILES=["panzergrenadiere.gd","jaegergruppe.gd"]

static func cards(api):
    var adapter=api.load_script("components/infanterie/sicherung.gd")
    if not adapter:return {}
    var previous=adapter.new()
    previous.configure()
    var result={previous.ID:previous}
    for file in FILES:
        var script=api.load_script("components/infanterie/"+file)
        if not script:return {}
        var group=adapter.new()
        group.configure(script.new(),previous)
        if result.has(group.ID) or group.SIZE not in [6,9] or group.PRICE<=0 or group.ID.is_empty():
            api.log_error("Invalid infantry squad "+group.ID)
            return {}
        var tool=CommandLayer.Tool.SQ_RIFLES if group.SIZE==9 else CommandLayer.Tool.SQ_SAPPERS
        if group.PRICE==SquadCards.book_price(SquadCards.index_of_tool(tool)):
            api.log_error("Price matches the default squad price for "+group.ID)
            return {}
        for existing in result.values():
            if existing.SIZE==group.SIZE and existing.PRICE==group.PRICE:
                api.log_error("Ambiguous barracks order for "+group.ID)
                return {}
        result[group.ID]=group
        previous=group
    return result

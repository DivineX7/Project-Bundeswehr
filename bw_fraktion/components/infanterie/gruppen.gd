extends RefCounted

# Stable wire order after the two Wiesel variants and the original guard.
# Append new squad files here. Both UIs and the multiplayer order channel
# consume this list. Each definition supplies its roster, photo and symbol.
const FILES=["panzergrenadiere.gd","jaegergruppe.gd"]

const K=SoldierClass.Kind
const ROLES={
    K.RIFLEMAN:"Rifleman", K.LMG:"MG3", K.MARKSMAN:"Marksman", K.SNIPER:"Sniper",
    K.SPOTTER:"Spotter", K.ROCKET:"Panzerfaust 3", K.MEDIC:"Medic", K.SUPPORT:"Support",
    K.DRONE:"Drone Operator", K.ENGINEER:"Engineer", K.MANPADS:"MANPADS",
    K.MORTAR:"Mortar", K.MORTAR_AMMO:"Ammo Bearer", K.ATGM:"ATGM", K.ATGM_AMMO:"Ammo Bearer"
}

# Use the actual roster so a kit change cannot leave stale counts in either menu.
static func loadout(roster,custom=false):
    var parts=PackedStringArray()
    for k in ROLES:
        var n=roster.count(k)
        if n==0:continue
        var item=ROLES[k]
        if custom and k==K.MARKSMAN:item="G28"
        parts.append(("%dx " % n if n>1 else "")+item)
    return " · ".join(parts)

static func squad_note(index):
    var roster=SquadCards.def(index).men_i.duplicate()
    # BLUE replaces standard marksmen with riflemen. Only Jägergruppe restores its G28.
    for i in roster.size():
        if roster[i]==K.MARKSMAN:roster[i]=K.RIFLEMAN
    return loadout(roster)

# Sandbox card.def and the RTS squad index are different number spaces.
# Match presets by squad ID, and individual soldiers by their role.
static func notes(sandbox=false):
    var T=CommandLayer.Tool
    var result={T.MEDEVAC:"Stretcher Bearer"}
    if sandbox:
        result=ROLES.duplicate()
        result[K.MORTAR]=loadout([K.MORTAR,K.MORTAR_AMMO])
        result[K.ATGM]=loadout([K.ATGM,K.ATGM_AMMO])
        result[K.SNIPER]=loadout([K.SNIPER,K.SPOTTER])
        result["air_defence"]=loadout([K.MANPADS,K.RIFLEMAN,K.MANPADS,K.RIFLEMAN])
    for tool in [T.SQ_RIFLES,T.SQ_MG,T.SQ_AT,T.SQ_RECON,T.SQ_SAPPERS,T.SQ_MANPADS,
            T.SQ_MORTARS,T.SQ_SNIPERS,T.SQ_ATGM,T.SQ_SUPPORT,T.SQ_SF]:
        var index=SquadCards.index_of_tool(tool)
        var key=SquadCards.def(index).id if sandbox else tool
        result[key]=squad_note(index)
    return result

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
    for squad in result.values():
        squad.note=loadout(squad.roster,true)
    return result

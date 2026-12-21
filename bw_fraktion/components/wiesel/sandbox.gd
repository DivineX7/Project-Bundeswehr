extends RefCounted

# The native roster has fixed hull indices. Keep one combined slot for
# limits, totals and formation placement. Only the individual tiles split the count.
class Counts extends AutoBattle:
    var roster
    var extras := {}

    func count(side: int, card: Dictionary) -> int:
        var total = roster.count(side,card)
        var taken = 0
        for n in extras.values():
            taken += n
        if taken > total:
            extras.clear()
            taken = 0
        return extras.get(card.bw_id,0) if card.has("bw_id") else total-taken

class Pair extends AutoBattlerPage:
    var picker
    var anchor
    var tiles := {}

    func step_card(u: Control, n: int) -> void:
        var amount = maxi(n,-battle.count(u.side,u.card))
        if not amount:
            return
        var change = picker.battle.step(u.side,u.card,amount)
        if u.card.has("bw_id"):
            var id = u.card.bw_id
            battle.extras[id] = battle.extras.get(id,0) + change
        u.pulse = 1.0
        picker._refresh()
        for tile in tiles.values():
            tile.queue_redraw()
        anchor.queue_redraw()

    func release():
        if is_instance_valid(anchor) and anchor.page == self:
            anchor.page = picker
            anchor.queue_redraw()
        for tile in tiles.values():
            if is_instance_valid(tile):
                tile.hide()
                tile.queue_free()
        queue_free()

var picker
var pairs := {}
var specs=[]
var icons={}
var previous={}

func setup(api):
    for name in ["mk20","tow"]:
        var entry=api.load_script("components/wiesel/"+name+".gd")
        if not entry:return
        var spec=entry.new().definition(null)
        specs.append(spec)
        icons[spec.id]=api.load_texture(api.mod_dir.path_join("components/wiesel/"+spec.icon))

func close():
    for pair in pairs.values():pair.release()
    pairs.clear()
    picker=null

func refresh(page,chosen):
    if specs.size()!=2:return
    if picker!=page:
        close()
        picker=page
    var anchor_spec=specs[0]
    var opening = pairs.is_empty() and not previous.is_empty()
    var restore = opening and previous.armies == picker.battle.to_dict().armies
    for side in picker._cards.size():
        var row = picker._cards[side]
        var anchor
        if side in chosen and picker.battle.factions[side] == Faction.Kind.BLUE:
            for c in row:
                if c.card.get("vehicle",false) and c.card.get("tool") == anchor_spec.tool:
                    anchor = c
                    break
        var pair = pairs.get(side)
        if pair and (not is_instance_valid(pair.anchor) or pair.anchor != anchor or pair.battle.roster != picker.battle):
            pair.release()
            pairs.erase(side)
            pair = null
        if not anchor:
            continue
        if not pair:
            pair = Pair.new()
            pair.picker = picker
            pair.battle = Counts.new()
            pair.battle.roster = picker.battle
            if restore:
                pair.battle.extras = previous.get(side,{}).duplicate()
            pair.anchor = anchor
            anchor.queue_redraw()
            anchor.page = pair
            for spec in specs:
                var tile = anchor.get_script().new()
                pair.tiles[spec.id] = tile
                tile.name = spec.id + "_" + str(side)
                tile.page = pair
                tile.side = side
                tile.card = anchor.card.duplicate()
                tile.card.name = spec.card
                tile.card.bw_id = spec.id
                tile.tex = icons.get(spec.id)
                tile.tooltip_text = spec.title + "\n" + spec.note
                picker.add_child(tile)
            pairs[side] = pair
        var last = row.back()
        var offset = last.position-row[-2].position
        var position = last.position
        pair.battle.count(side,anchor.card)
        for tile in pair.tiles.values():
            position += offset
            tile.size = last.size
            tile.position = position
            tile.queue_redraw()
    if not pairs.is_empty():previous.clear()

func counts():
    var result={}
    previous={"armies":picker.battle.to_dict().armies.duplicate(true)}
    for side in pairs:
        var pair=pairs[side]
        if not is_instance_valid(pair.anchor) or not pair.anchor in picker._cards[side]:continue
        var normal=pair.battle.count(side,pair.anchor.card)
        var extras=pair.battle.extras
        previous[side]=extras.duplicate()
        result[str(side)]=[normal,extras.get(specs[0].id,0),extras.get(specs[1].id,0)]
    return result

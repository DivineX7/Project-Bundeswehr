extends RefCounted

# The native roster has fixed hull indices. Keep one combined slot for
# limits, totals and formation placement. Split both sets of cards by variant.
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
    var restored=false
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
var tray
var origin
var carriers={}
var adapter

class CarrierCard extends SandboxTray._Card:
    func armed() -> bool:
        var selected=tray.sandbox.tool.get("card",{})
        return super.armed() and selected.get("bw_id","")==card.get("bw_id","")

func clear_tray():
    for tile in carriers.values():
        if is_instance_valid(tile):
            tile.hide()
            tile.queue_free()
    carriers.clear()
    if is_instance_valid(tray) and is_instance_valid(origin) and origin in tray._cards:
        if origin is CarrierCard:adapter.swap(origin,SandboxTray._Card,SandboxTray._Card)
        tray._layout()
    tray=null
    origin=null

func deploy(panel):
    if panel!=tray or not is_instance_valid(origin) or not origin in panel._cards:clear_tray()
    if not panel or specs.is_empty():return
    var vehicles=panel._cards.filter(func(c):return c.card.get("vehicle",false))
    if vehicles.is_empty():return
    if not tray:
        for tile in vehicles:
            if tile.card.tool==specs[0].tool:origin=tile
        if not origin:return
        tray=panel
        adapter.swap(origin,SandboxTray._Card,CarrierCard)
        for spec in specs:
            var tile=CarrierCard.new()
            tile.tray=panel
            tile.card=origin.card.duplicate()
            tile.card.bw_id=spec.id
            tile.card.name=spec.card
            tile.tex=icons[spec.id]
            tile.tooltip_text=spec.title+" · "+spec.note
            panel.add_child(tile)
            carriers[spec.id]=tile
    for tile in carriers.values():
        tile.visible=origin.visible
        tile.queue_redraw()
    if not origin.visible:return
    # Keep all rows inside the native vehicle area, including compact mode.
    var first=vehicles[0]
    var base=first.position
    var columns=vehicles.filter(func(c):return c.position.y==base.y).size()
    if columns<1:return
    var step=vehicles[1].position.x-base.x if columns>1 else first.size.x
    vehicles.append_array(carriers.values())
    var height=floorf((panel._goal_y-base.y-6)/ceili(float(vehicles.size())/columns))
    for i in vehicles.size():
        vehicles[i].position=base+Vector2(step*(i%columns),floori(float(i)/columns)*height)
        vehicles[i].size=Vector2(first.size.x,height-4)

func setup(api,helper):
    adapter=helper
    for name in ["mk20","tow","puma"]:
        var entry=api.load_script("components/wiesel/"+name+".gd")
        if not entry:return
        var spec=entry.new().definition(null)
        specs.append(spec)
        var folder="puma" if name=="puma" else "wiesel"
        icons[spec.id]=api.load_texture(api.mod_dir.path_join("components/"+folder+"/"+spec.icon))

func close():
    for pair in pairs.values():pair.release()
    if not pairs.is_empty() and is_instance_valid(picker) and picker.battle:picker._layout()
    pairs.clear()
    picker=null

func remove_side(side):
    var pair=pairs.get(side)
    if not pair:return
    if picker.battle.factions[side]==Faction.Kind.BLUE and is_instance_valid(pair.anchor):
        for tile in pair.tiles.values():
            pair.step_card(tile,-pair.battle.count(side,tile.card))
    pair.release()
    pairs.erase(side)

func refresh(page,chosen):
    if specs.is_empty():return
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
                pair.restored = previous.has(side)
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
                tile.tooltip_text = spec.title + " · " + spec.note
                picker.add_child(tile)
            pairs[side] = pair
        pair.battle.count(side,anchor.card)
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
        var counts_for_side=[normal]
        for spec in specs:counts_for_side.append(extras.get(spec.id,0))
        result[str(side)]=counts_for_side
    return result

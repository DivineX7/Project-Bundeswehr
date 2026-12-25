extends RefCounted

# Preserve native sectioning for the individual men and hulls only. Sandbox
# asks for a fresh loadout for previews, automatic placement and the fight.
class Formation extends Army:
    var formations=[]

    func to_loadout() -> Loadout:
        var remainder=duplicate_army()
        for group in formations:
            remainder.men[SoldierClass.Kind.RIFLEMAN]-=group.SIZE
        var result=remainder.to_loadout()
        if not remainder.total_men():result.squads.clear()
        for group in formations:
            result.squads.append(group.roster.duplicate())
        return result

    # Keep the original Army counters in the advertised match description.
    # Changing them after a client has joined triggers a second map load.
    # Only the hand-placement inventory needs the individual roles.
    func inventory():
        var available=duplicate_army()
        for group in formations:
            available.men[SoldierClass.Kind.RIFLEMAN]-=group.SIZE
            for kind in group.roster:available.men[kind]+=1
        return available

    func prepare(source,orders,registry):
        hulls=source.hulls.duplicate()
        men=source.men.duplicate()
        sections=source.sections
        var remaining=men[SoldierClass.Kind.RIFLEMAN]
        for group in registry.values():
            var n=orders.get(group.ID,0)
            if n<=0 or n*group.SIZE>remaining:continue
            remaining-=n*group.SIZE
            for i in n:formations.append(group)

var originals={}

func install(session,orders):
    var armies=session.cfg.sandbox_armies
    for side in session.sides:
        if side>=armies.size() or not armies[side] is Army:continue
        var formation=Formation.new()
        formation.prepare(armies[side],orders.get(str(side),{}),session.barracks_cards)
        if formation.formations.is_empty():continue
        originals[side]=armies[side]
        armies[side]=formation
        var hand=session.game.sandbox.hand
        if side<hand.left.size():hand.left[side]=formation.inventory()

func restore(session):
    for side in originals:
        var armies=session.cfg.sandbox_armies
        if side<armies.size() and armies[side] is Formation:armies[side]=originals[side]
    originals.clear()

# The army editor counts individual people. Reserve the exact number of
# infantry in its rifle column, split the display and keep whole groups only.
class Counts extends AutoBattle:
    var roster
    var rifle
    var groups
    var orders={}

    func reserved():
        var total=0
        for id in orders:total+=orders[id]*groups[id].SIZE
        return total

    func count(side:int,card:Dictionary) -> int:
        var total=roster.count(side,rifle)
        if reserved()>total:orders.clear() # Native CLEAR.
        if card.has("bw_id"):return orders.get(card.bw_id,0)
        return total-reserved()

class Page extends AutoBattlerPage:
    var restored=false
    var picker
    var anchor
    var tiles={}

    func step_card(tile:Control,n:int) -> void:
        var amount=maxi(n,-battle.count(tile.side,tile.card))
        if amount==0:return
        var size=tile.card.men
        var applied=picker.battle.step(tile.side,battle.rifle,amount*size)
        if tile.card.has("bw_id"):
            var rest=applied%size
            if rest:picker.battle.step(tile.side,battle.rifle,-rest)
            var id=tile.card.bw_id
            battle.orders[id]=battle.orders.get(id,0)+int(applied/size)
        tile.pulse=1.0
        picker._refresh()
        anchor.queue_redraw()
        for c in tiles.values():c.queue_redraw()

    func release(remove):
        if is_instance_valid(anchor) and anchor.page==self:
            if remove and battle.roster.factions[anchor.side]==Faction.Kind.BLUE:
                battle.count(anchor.side,anchor.card)
                if battle.reserved():battle.roster.step(anchor.side,battle.rifle,-battle.reserved())
            anchor.page=picker
            anchor.queue_redraw()
        for tile in tiles.values():
            if is_instance_valid(tile):
                tile.hide()
                tile.queue_free()
        queue_free()

var groups={}
var pages={}
var textures={}
var photos={}
var previous={}
var tray
var origin
var presets={}

func clear_tray():
    for tile in presets.values():
        if is_instance_valid(tile):
            tile.hide()
            tile.queue_free()
    presets.clear()
    if is_instance_valid(tray) and is_instance_valid(origin) and origin in tray._cards:
        tray._layout()
    tray=null
    origin=null

func deploy(panel,art,edited):
    if tray!=panel or not is_instance_valid(origin) or not origin in panel._cards:clear_tray()
    if not panel or panel._cards.is_empty():return
    var stock=panel._cards.filter(func(c):return c.squad)
    if stock.is_empty():return
    if not tray:
        prepare(panel._cards,art,edited)
        if photos.is_empty():return
        tray=panel
        origin=stock[0]
        for group in groups.values():
            var tile=origin.get_script().new()
            tile.tray=panel
            tile.squad=true
            tile.card=origin.card.duplicate()
            tile.card.bw_id=group.ID
            tile.card.squad=group.ID
            tile.card.name=group.TITLE.to_upper()
            tile.card.men=group.SIZE
            tile.tex=photos[group.ID]
            tile.tooltip_text=group.note
            panel.add_child(tile)
            presets[group.ID]=tile
    for tile in presets.values():tile.visible=origin.visible
    if not origin.visible:return
    var columns=stock.filter(func(c):return c.position.y==origin.position.y).size()
    if columns<1:return
    var gap=stock[1].position.x-origin.position.x-origin.size.x if columns>1 else 4
    var base=origin.position
    stock.append_array(presets.values())
    var height=(panel._veh_y-base.y-20)/ceili(float(stock.size())/columns)
    for i in stock.size():
        stock[i].position=base+Vector2((origin.size.x+gap)*(i%columns),floori(float(i)/columns)*height)
        stock[i].size=Vector2(origin.size.x,height-4)

var notes={}

func setup(api):
    var registry=api.load_script("components/infanterie/gruppen.gd")
    if registry:
        groups=registry.cards(api)
        notes=registry.notes(true)

func note(card):
    return notes.get(card.get("squad",card.get("kind")),"")

func _texture_for(tool):
    return textures.get(tool)

func prepare(row,art,edited):
    if not photos.is_empty():return
    for tile in row:
        if tile.card.get("vehicle",false):continue
        var source=edited[tile].tex if edited.has(tile) else tile.tex
        textures[tile.card.tool]=source
    for group in groups.values():
        var image=group.artwork.portrait(art,self) if group.artwork else art.guard_portrait(self)
        if not image:
            photos.clear()
            return
        photos[group.ID]=image

func refresh(picker,chosen,art,edited):
    for side in picker._cards.size():
        var row=picker._cards[side]
        var anchor
        if side in chosen and art:
            for tile in row:
                if tile.card.tool==CommandLayer.Tool.RIFLEMAN:
                    anchor=tile
                    break
        var page=pages.get(side)
        if page and (not is_instance_valid(page.anchor) or page.anchor!=anchor or page.picker!=picker):
            page.release(side not in chosen)
            pages.erase(side)
            page=null
        if not anchor:continue
        if not page:
            prepare(row,art,edited)
            if photos.is_empty():continue
            page=Page.new()
            page.picker=picker
            page.anchor=anchor
            page.battle=Counts.new()
            page.battle.groups=groups
            page.battle.roster=picker.battle
            page.battle.rifle=anchor.card
            if previous.get("armies")==picker.battle.to_dict().armies:
                page.battle.orders=previous.get(str(side),{}).duplicate()
                page.restored=previous.has(str(side))
            anchor.page=page
            pages[side]=page
            for group in groups.values():
                var tile=anchor.get_script().new()
                page.tiles[group.ID]=tile
                tile.name=group.ID+"_"+str(side)
                tile.page=page
                tile.side=side
                tile.card=anchor.card.duplicate()
                tile.card.bw_id=group.ID
                tile.card.name=group.TITLE.to_upper()
                tile.card.men=group.SIZE
                tile.tex=photos[group.ID]
                tile.tooltip_text=group.note
                picker.add_child(tile)
        page.battle.count(side,anchor.card)

func counts(picker):
    var result={}
    for side in pages:
        var page=pages[side]
        if not is_instance_valid(page.anchor):continue
        page.battle.count(side,page.anchor.card)
        result[str(side)]=page.battle.orders.duplicate()
    previous=result.duplicate(true)
    previous.armies=picker.battle.to_dict().armies.duplicate(true)
    return result

func close():
    for page in pages.values():page.release(false)
    pages.clear()

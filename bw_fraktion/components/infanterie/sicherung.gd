extends RefCounted

# Match the native training slot to the roster so limits, cycle time
# and reserved personnel agree for both six- and nine-person squads.
var ID = "bw_sicherung"
var TITLE = "Sicherungsgruppe"
var PRICE = 135
var note = "6 × G36 · Sicherung von Stellungen und Nachschubwegen"
var roster = []
var artwork
var position_after
var SIZE = 6
const T = CommandLayer.Tool

var session
var rules
var slot
var card
var portrait
var mark
var cooldown = 0.0
var FIG = &"bw_sicherung"
const RIFLES = &"rifles"

func _mark_key():
    return "%d|%s|-1" % [Faction.Kind.BLUE,FIG]

# Use the composition at delivery. An ordinary rifle squad which loses
# three men must keep its own symbol. Leave the stock rifle texture alone.
func sync_marks(cmd,restore=false):
    var hud=cmd.get("_unit_marks") if is_instance_valid(cmd) else null
    if not is_instance_valid(hud) or not hud.get("ours") is Array:return
    if not restore:
        if not mark or not session.owns(cmd.team):return
        UnitFigures._tex[_mark_key()]=mark
    for row in hud.ours:
        if restore:
            if row.fig!=FIG:continue
            row.fig=RIFLES
        else:
            if row.fig!=RIFLES or not is_instance_valid(row.sq):continue
            var kinds=row.sq.get_meta(&"made_kinds",[])
            if artwork:
                if not artwork.matches_squad(row.sq,session.wiesel.client()):continue
            elif kinds.size()!=SIZE or kinds.count(SoldierClass.Kind.RIFLEMAN)!=SIZE:continue
            row.fig=FIG
        var node=hud._nodes.get(row.id)
        if is_instance_valid(node) and node.get("e") is Dictionary:
            node.e.fig=row.fig
            node.queue_redraw()

func setup(owner,definition=null,previous=null):
    session=owner
    if definition:
        ID=definition.ID
        TITLE=definition.TITLE
        PRICE=definition.PRICE
        FIG=StringName(ID)
        roster=definition.ROSTER.duplicate()
        SIZE=roster.size()
        note=definition.NOTE
        artwork=definition
        mark=artwork.mark()
        position_after=previous
    else:
        roster.resize(SIZE)
        roster.fill(SoldierClass.Kind.RIFLEMAN)
    rules=owner.wiesel.rules.get_script().new()
    rules.trainer=Facility.Kind.BARRACKS
    var tool=T.SQ_RIFLES if SIZE==9 else T.SQ_SAPPERS
    slot=SquadCards.unit_of(SquadCards.index_of_tool(tool))
    rules.codes={ID:slot}
    rules.filter_order=_matches_order

# The paid amount is recorded per entry and follows the entry on cancellation.
# Native engineers cost 440 and rifle squads 275 before discounts.
func _matches_order(site,i,_id):
    var link=session.wiesel.link
    if link and link.barracks and session.wiesel.client():
        return link.barracks.matches(link,site,i,ID)
    return i<site.queue_paid.size() and site.queue_paid[i].x==PRICE

func delivery(site,unit):
    return unit==slot and site.last_paid.x==PRICE

func quote(site,team,owner):
    var net=session.game.supply
    var men=SIZE if SupplyNet.manpower_enabled() else 0
    var reason=""
    if not rules.eligible(site,team,owner):
        reason="NEEDS BARRACKS"
    elif not site.supplied():
        reason="NEEDS SUPPLY"
    elif net.balance(team,owner)<PRICE:
        reason="NOT ENOUGH RESOURCES"
    elif men and not net.has_men(team,men,owner):
        reason="NOT ENOUGH MANPOWER"
    elif ArmyCap.active(session.game) and not ArmyCap.fits(net,team,SIZE,owner,true):
        reason="UNIT CAP REACHED"
    elif MenCap.on() and not MenCap.room(net,team,SIZE,true):
        reason="MANPOWER CAP REACHED"
    return {"price":PRICE,"men":men,"reason":reason}

func allowed(team):
    var g=session.game
    if not is_instance_valid(g) or g.cfg!=session.cfg or g.match_over or not session.owns(team):return false
    var net=g.supply
    return is_instance_valid(net) and not net.campaign_rules() and not net.hunt_rules() and not net.survival_rules() and not InfantryMode.is_out(T.SQ_RIFLES) and SquadCards.men_of_unit(slot)==SIZE

func submit(site,id,team,owner,cancel):
    if id!=ID or session.wiesel.client() or not allowed(team):return false
    var net=session.game.supply
    if not rules.eligible(site,team,owner) or not site in net.facilities:return false
    cooldown=0
    if cancel:return rules.cancel(net,site,id,owner)
    var q=quote(site,team,owner)
    return q.reason=="" and rules.enqueue(net,site,id,owner,q)

func _order(cancel=false):
    var g=session.game
    if not is_instance_valid(g) or not is_instance_valid(g.command) or g.command.spectating or not allowed(g.command.team):return
    var site=rules.cancel_site(g,ID) if cancel else rules.factory(g)
    if not is_instance_valid(site):return
    if session.wiesel.client():
        session.wiesel.link.request(site,ID,cancel)
    else:
        submit(site,ID,g.command.team,g.command.force,cancel)

func clear_card():
    if is_instance_valid(card):
        card.hide()
        if card.get_parent():card.get_parent().remove_child(card)
        card.queue_free()
    card=null

func close():
    clear_card()
    var g=session.game
    if is_instance_valid(g):sync_marks(g.command,true)
    if mark and UnitFigures._tex.get(_mark_key())==mark:UnitFigures._tex.erase(_mark_key())
    if not session.wiesel.client() and is_instance_valid(g) and g.cfg==session.cfg and is_instance_valid(g.supply):
        rules.release(g.supply,session.sides)
    rules.filter_order=Callable()

func tick(delta):
    var cmd=session.game.command
    sync_marks(cmd)
    cooldown-=delta
    if cooldown>0:return
    cooldown=0.15
    if not is_instance_valid(cmd) or cmd.spectating or not allowed(cmd.team):
        clear_card()
        return
    var bar=cmd.get("_rts_sidebar")
    var grid=bar.get("_grid") if is_instance_valid(bar) else null
    var anchor=bar._cards.get(T.SQ_RIFLES) if is_instance_valid(grid) else null
    if not is_instance_valid(anchor) or anchor.get_parent()!=grid or not anchor.visible:
        clear_card()
        return
    if not portrait:
        if not session.uniform.card_art:return
        var art=session.uniform.card_art
        portrait=artwork.portrait(art,bar) if artwork else art.guard_portrait(bar)
        if not artwork:mark=art.guard_mark()
        if not portrait and not artwork:portrait=session.uniform.card_icon(bar._texture_for(T.SQ_RIFLES))
        if not portrait:return
    if not is_instance_valid(card) or card.is_queued_for_deletion() or card.get_parent()!=grid:
        clear_card()
        card=anchor.get_script().new()
        card.name=ID
        card.size_flags_horizontal=anchor.size_flags_horizontal
        grid.add_child(card)
        card.initialise(anchor._look)
        if mark:
            var badge=TextureRect.new()
            badge.name="SquadMark" if artwork else "GuardMark"
            badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
            badge.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
            badge.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
            badge.texture=mark
            badge.modulate=Color("cddcaa")
            card.add_child(badge)
            badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
            badge.position=Vector2(2,4)
            badge.size=Vector2(25,19)
        card.pressed.connect(_order)
        card.cancel_pressed.connect(_order.bind(true))
    card.custom_minimum_size=anchor.custom_minimum_size
    if position_after and is_instance_valid(position_after.card) and position_after.card.get_parent()==grid:
        anchor=position_after.card
    if card.get_index()!=anchor.get_index()+1:grid.move_child(card,anchor.get_index()+1)
    var q=quote(rules.factory(session.game),cmd.team,cmd.force)
    var queue=rules.state(session.game,ID)
    if queue.running and queue.seconds>0:
        queue.rate=(1.0-queue.progress)/queue.seconds
    var item={"tool":-1,"name":TITLE.to_upper(),"cost":PRICE,"was":PRICE,
        "cat":bar._category,"ok":q.reason=="","why":q.reason,"note":note,
        "roll":"","current":false,"queue":queue,"keep":true}
    card.update_view(item,portrait,queue,true)
    if card.men!=q.men:
        card.men=q.men
        card._face.queue_redraw()
    card.tooltip_text=TITLE+"\n"+note+"\n"+(q.reason if q.reason else "Linksklick zum Ausbilden")
    if queue.count:card.tooltip_text+=" · Rechtsklick zum Stornieren"

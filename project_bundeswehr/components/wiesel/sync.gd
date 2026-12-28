extends RefCounted

# NetSession sends reliable packets when snapshot=false. The game still owns
# movement, damage, firing and the vehicle lifecycle. Clients never buy hulls.
# Bosch helicopters register legacy request/reply handlers on 117/118.
const ORDER=90
const STATE=91
const TAG=0x42575733
const MK20_AMMO=0x4D4B3230
const SANDBOX_CARD=0x42574331
const SANDBOX_STOCK=0x42575331
const AMMO_BYTES=8
const VARIANTS=["bw_wiesel_mk20","bw_wiesel_tow","bw_puma_s1"]
# The first two vehicle indices are stable. Barracks cards share ORDER.
var PURCHASES=VARIANTS.duplicate()
var units
var ng
var net
var variants={}
var last_order={}
var next_send=0
var refresh=0
var known={}
var last_ammo={}
var remote_ammo={}
var seats={}
var barracks
var hand
var native_order: Callable
var selections={}
var sent_stock={}

func setup(owner):
    units=owner
    ng=units.session.game.net_game
    net=ng.get_node_or_null("NetSession")
    if not is_instance_valid(net):return false
    for channel in [ORDER,STATE]:
        if channel in net.Msg.values() or net.handlers.has(channel):return false
    net.handlers[ORDER]=_order
    net.handlers[STATE]=_state
    return true

func close():
    if is_instance_valid(net):
        if native_order.is_valid() and net.handlers.get(net.Msg.ORDER)==_sandbox_order:
            net.handlers[net.Msg.ORDER]=native_order
        if net.handlers.get(ORDER)==_order:net.handlers.erase(ORDER)
        if net.handlers.get(STATE)==_state:net.handlers.erase(STATE)
    native_order=Callable()
    hand=null
    units=null

func bind_hand(value):
    hand=value
    if not net.is_host():return
    native_order=net.handlers.get(net.Msg.ORDER,Callable())
    if native_order.is_valid():net.handlers[net.Msg.ORDER]=_sandbox_order

# These reliable messages only identify a card. Native orders still control
# the position, quantity, permissions and whether a drop happens at all.
func select_carrier(id):
    if not hand or not net.is_client():return
    var b=net.packet(ORDER)
    b.put_u32(SANDBOX_CARD)
    b.put_u8(VARIANTS.find(id)+1)
    net.send(b,1,false)

func _select(peer,b):
    if not hand or b.get_available_bytes()!=5 or b.get_u32()!=SANDBOX_CARD:return
    selections.erase(peer)
    var index=b.get_u8()
    if index<1 or index>VARIANTS.size() or net.clients[peer].stage!=net.Stage.LIVE:return
    if ng.team_of_peer(peer) in hand.bw_sides:selections[peer]=VARIANTS[index-1]

func _sandbox_order(peer,b):
    if not selections.has(peer):
        native_order.call(peer,b)
        return
    var team=ng.team_of_peer(peer)
    var id=selections[peer]
    selections.erase(peer)
    if team in hand.bw_sides:hand.issuing_card[team]=id
    native_order.call(peer,b)
    hand.issuing_card.erase(team)

# The client's native inventory contains only the shared Bradley count.
# Keep the four tray counters authoritative even after removals.
func _send_stock(peer,full):
    if not hand or hand.sb.fighting():return
    var t=ng.team_of_peer(peer)
    if not hand.carriers.has(t):return
    var remaining=hand.remaining(t)
    if not full and sent_stock.get(peer)==remaining:return
    var b=net.packet(STATE)
    b.put_u32(SANDBOX_STOCK)
    b.put_u8(t)
    for id in [""]+VARIANTS:b.put_u16(clampi(remaining.get(id,0),0,65535))
    net.send(b,peer,false)
    sent_stock[peer]=remaining

func _receive_stock(b):
    if not hand or b.get_available_bytes()!=9:return
    var t=b.get_u8()
    if t not in hand.bw_sides:return
    var remaining={}
    for id in [""]+VARIANTS:remaining[id]=b.get_u16()
    hand.client_stock[t]=remaining

func authorized(peer,team,owner):
    return net.is_host() and net.clients.has(peer) and net.clients[peer].stage==net.Stage.LIVE and team>=0 and units.session.owns(team) and ng.team_of_peer(peer)==team and ng.force_of_peer(peer)==owner

func _position(site):
    return Vector2(site.global_position.x,site.global_position.z)

func request(site,id,cancel):
    if not net.is_client() or id not in PURCHASES:return
    var b=net.packet(ORDER)
    var at=_position(site)
    b.put_u32(TAG)
    b.put_u8(PURCHASES.find(id))
    b.put_u8(int(cancel))
    b.put_float(at.x)
    b.put_float(at.y)
    net.send(b,1,false)

func _order(peer,b):
    if not net.is_host() or not net.clients.has(peer):return
    if units.session.sandbox_mode:
        _select(peer,b)
        return
    if not is_instance_valid(units.session.game) or not is_instance_valid(units.session.game.supply):return
    if b.get_available_bytes()!=14 or b.get_u32()!=TAG:return
    var index=b.get_u8()
    var cancel=b.get_u8()
    var at=Vector2(b.get_float(),b.get_float())
    if index>=PURCHASES.size() or cancel>1 or not at.is_finite():return
    var team=ng.team_of_peer(peer)
    var owner=ng.force_of_peer(peer)
    if not authorized(peer,team,owner):return
    # Permit consecutive clicks, including multiple orders in one network tick.
    var window=Time.get_ticks_msec()/1000
    var burst=last_order.get(peer,{})
    if burst.get("window")!=window:
        burst={"window":window,"count":0}
        last_order[peer]=burst
    if burst.count>=24:return
    burst.count+=1
    # Facility IDs are process-local. Resolve the requested position only
    # among the sender's live factories, never trust peer cost or force.
    var handler=units if index<VARIANTS.size() else units.session.barracks_cards.get(PURCHASES[index])
    if not handler:return
    for site in units.session.game.supply.facilities:
        if handler.rules.eligible(site,team,owner) and _position(site).distance_squared_to(at)<1.0:
            handler.submit(site,PURCHASES[index],team,owner,cancel==1)
            next_send=0
            return

func classify(v):
    # Wait for the authoritative kind before allowing the Marder pass.
    var id=ng.id_of(v)
    if id<=0:return true
    var kind=variants.get(id,-1)
    if kind<0:return true
    if kind==0:return false
    units.registry.configure(VARIANTS[kind-1],v)
    return true

# The Bradley snapshot reports whole magazines. The MK20 starts with a
# partial one (370 reserve rounds). Keep exact counts separate from gameplay.
func mk20_readout(v):
    return remote_ammo.get(ng.id_of(v))

func _send_ammo(peer,rows,full):
    if rows.is_empty() and not full:return
    var b=net.packet(STATE)
    b.put_u32(MK20_AMMO)
    b.put_u8(int(full))
    b.put_u16(rows.size())
    for id in rows:
        var ammo=rows[id]
        b.put_u32(id)
        b.put_u8(ammo.belt)
        b.put_u16(ammo.reserve)
        b.put_u8(int(ammo.changing))
    net.send(b,peer,false)

func _receive_ammo(b):
    if b.get_available_bytes()<3:return
    var full=b.get_u8()
    var count=b.get_u16()
    if full>1 or b.get_available_bytes()!=AMMO_BYTES*count:return
    var rows={}
    for i in count:
        var id=b.get_u32()
        var belt=b.get_u8()
        var reserve=b.get_u16()
        var changing=b.get_u8()
        if id==0 or rows.has(id) or belt>30 or reserve>370 or changing>1:return
        rows[id]={"belt":belt,"reserve":reserve,"changing":bool(changing)}
    if full:remote_ammo=rows
    else:remote_ammo.merge(rows,true)

func tick():
    var now=Time.get_ticks_msec()
    if now<next_send:return
    next_send=now+200
    if net.is_client() and barracks:barracks.apply_groups(self)
    if not net.is_host():return
    var live=[]
    for peer in net.clients:
        if net.clients[peer].stage==net.Stage.LIVE:live.append(peer)
    if live.is_empty():
        seats.clear()
        last_ammo.clear()
        if barracks:barracks.sent.clear()
        return
    var full=now>=refresh or live!=seats.keys()
    var rows={}
    var ammo={}
    var updates={}
    for v in units.session.game.vehicles:
        if not is_instance_valid(v) or v.dead or not units.session.owns(v.team) or v.kind!=Vehicle.Kind.BRADLEY:continue
        var id=ng.id_of(v)
        if id<=0:continue
        # A joiner's drop can be replicated before deferred fitting installs
        # bw_unit_id. Sending zero even once would fit a Marder on the client.
        var variant=v.get_meta(&"bw_unit_id","")
        rows[id]=VARIANTS.find(variant if variant!="" else v.get_meta(&"bw_carrier",""))+1
        if variant==VARIANTS[0] and v.hull_ammo:
            var state={"belt":v._mg_belt,"reserve":v.hull_ammo.stow,"changing":v._mg_reload>0}
            ammo[id]=state
            if full or last_ammo.get(id)!=state:
                updates.get_or_add(v.team,{})[id]=state
    last_ammo=ammo
    var changed={}
    for id in rows:
        if full or known.get(id)!=rows[id]:changed[id]=rows[id]
    if full:refresh=now+3000
    known=rows
    var next={}
    for peer in live:
        next[peer]=true
        if hand:_send_stock(peer,full)
        _send_ammo(peer,updates.get(ng.team_of_peer(peer),{}),full)
        if barracks:
            if not units.session.sandbox_mode:barracks.send_queues(self,peer,full)
            barracks.send_groups(self,peer,full)
        if changed.is_empty() and not full:continue
        var b=net.packet(STATE)
        b.put_u32(TAG)
        b.put_u8(int(full))
        b.put_u16(changed.size())
        for id in changed:
            b.put_u32(id)
            b.put_u8(changed[id])
        net.send(b,peer,false)
    seats=next

func _state(peer,b):
    if peer!=1 or not net.is_client() or b.get_available_bytes()<6:return
    var tag=b.get_u32()
    if tag==SANDBOX_STOCK:
        _receive_stock(b)
        return
    if tag==0x50554D41:
        if units.puma and units.puma.sync:units.puma.sync.receive(b)
        return
    if tag==MK20_AMMO:
        _receive_ammo(b)
        return
    if barracks and tag==barracks.GROUPS:
        barracks.receive_groups(self,b)
        return
    if barracks and tag==barracks.TAG:
        barracks.receive(b)
        return
    if tag!=TAG or b.get_available_bytes()<3:return
    var full=b.get_u8()
    var count=b.get_u16()
    if full>1 or b.get_available_bytes()!=5*count:return
    var rows={} if full else variants.duplicate()
    for i in count:
        var id=b.get_u32()
        var variant=b.get_u8()
        if variant>VARIANTS.size():return
        rows[id]=variant
    variants=rows

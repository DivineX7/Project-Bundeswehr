extends RefCounted

# NetSession sends reliable packets when snapshot=false. The game still owns
# movement, damage, firing and the vehicle lifecycle. Clients never buy hulls.
const ORDER=117
const STATE=118
const TAG=0x42575732
const VARIANTS=["bw_wiesel_mk20","bw_wiesel_tow"]
var units
var ng
var net
var variants={}
var jobs=[]
var last_order={}
var next_send=0
var refresh=0
var known={}
var seats={}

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
        if net.handlers.get(ORDER)==_order:net.handlers.erase(ORDER)
        if net.handlers.get(STATE)==_state:net.handlers.erase(STATE)
    units=null

func authorized(peer,team,owner):
    return net.is_host() and net.clients.has(peer) and net.clients[peer].stage==net.Stage.LIVE and team>=0 and units.session.owns(team) and ng.team_of_peer(peer)==team and ng.force_of_peer(peer)==owner

func _position(site):
    return Vector2(site.global_position.x,site.global_position.z)

func request(site,id,cancel):
    if not net.is_client() or id not in VARIANTS:return
    var b=net.packet(ORDER)
    var at=_position(site)
    b.put_u32(TAG)
    b.put_u8(VARIANTS.find(id))
    b.put_u8(int(cancel))
    b.put_float(at.x)
    b.put_float(at.y)
    net.send(b,1,false)

func _order(peer,b):
    if not net.is_host() or not net.clients.has(peer) or units.session.sandbox_mode:return
    if not is_instance_valid(units.session.game) or not is_instance_valid(units.session.game.supply):return
    if b.get_available_bytes()!=14 or b.get_u32()!=TAG:return
    var index=b.get_u8()
    var cancel=b.get_u8()
    var at=Vector2(b.get_float(),b.get_float())
    if index>=VARIANTS.size() or cancel>1 or not at.is_finite():return
    var team=ng.team_of_peer(peer)
    var owner=ng.force_of_peer(peer)
    if not authorized(peer,team,owner):return
    var now=Time.get_ticks_msec()
    if now-last_order.get(peer,-100)<100:return
    last_order[peer]=now
    # Facility IDs are process-local. Resolve the requested position only
    # among the sender's live factories, never trust peer cost or force.
    for site in units.session.game.supply.facilities:
        if units.rules.eligible(site,team,owner) and _position(site).distance_squared_to(at)<1.0:
            units.submit(site,VARIANTS[index],team,owner,peer,cancel==1)
            next_send=0
            return

func job_for(site):
    for job in jobs:
        if job.at.distance_squared_to(_position(site))<1.0:return job
    return null

func classify(v):
    # Wait for the authoritative kind before allowing the Marder pass.
    var id=ng.id_of(v)
    if id<=0:return true
    var kind=variants.get(id,-1)
    if kind<0:return true
    if kind==0:return false
    units.registry.configure(VARIANTS[kind-1],v)
    return true

func tick():
    if not net.is_host():return
    var now=Time.get_ticks_msec()
    if now<next_send:return
    next_send=now+200
    var live=[]
    for peer in net.clients:
        if net.clients[peer].stage==net.Stage.LIVE:live.append(peer)
    if live.is_empty():
        seats.clear()
        return
    var rows={}
    for v in units.session.game.vehicles:
        if not is_instance_valid(v) or v.dead or not units.session.owns(v.team) or v.kind!=Vehicle.Kind.BRADLEY:continue
        var id=ng.id_of(v)
        if id>0:rows[id]=VARIANTS.find(v.get_meta(&"bw_unit_id",""))+1
    var full=now>=refresh or live!=seats.keys()
    var changed={}
    for id in rows:
        if full or known.get(id)!=rows[id]:changed[id]=rows[id]
    if full:refresh=now+3000
    known=rows
    var next={}
    for peer in live:
        var team=ng.team_of_peer(peer)
        var orders=[]
        for job in units.pending.values():
            if job.team==team:orders.append(job)
        next[peer]=orders.size()
        if changed.is_empty() and not full and orders.is_empty() and not seats.get(peer,0):continue
        var b=net.packet(STATE)
        b.put_u32(TAG)
        b.put_u8(int(full))
        b.put_u16(changed.size())
        for id in changed:
            b.put_u32(id)
            b.put_u8(changed[id])
        b.put_u16(orders.size())
        for job in orders:
            var at=_position(job.site)
            b.put_float(at.x)
            b.put_float(at.y)
            b.put_u8(VARIANTS.find(job.id))
            b.put_u8(int(job.peer==peer))
            b.put_u8(int(job.site.supplied() and job.site.queue.is_empty()))
            b.put_u32(job.price)
            b.put_float(job.duration)
            b.put_float(job.left)
        net.send(b,peer,false)
    seats=next

func _state(peer,b):
    if peer!=1 or not net.is_client() or b.get_available_bytes()<9 or b.get_u32()!=TAG:return
    var full=b.get_u8()
    var count=b.get_u16()
    if full>1 or b.get_available_bytes()<5*count+2:return
    var rows={} if full else variants.duplicate()
    for i in count:
        var id=b.get_u32()
        var variant=b.get_u8()
        if variant>VARIANTS.size():return
        rows[id]=variant
    var n=b.get_u16()
    if b.get_available_bytes()!=23*n:return
    var received=[]
    for i in n:
        var at=Vector2(b.get_float(),b.get_float())
        var index=b.get_u8()
        var mine=b.get_u8()
        var running=b.get_u8()
        var price=b.get_u32()
        var duration=b.get_float()
        var left=b.get_float()
        if not at.is_finite() or index>=VARIANTS.size() or mine>1 or running>1 or price==0:return
        if not is_finite(duration) or not is_finite(left) or duration<=0 or left<0 or left>duration:return
        received.append({"at":at,"id":VARIANTS[index],"mine":mine==1,"running":running==1,
            "price":price,"duration":duration,"left":left})
    variants=rows
    jobs=received
    units.cooldown=0

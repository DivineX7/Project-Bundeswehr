extends RefCounted

# Native clients receive training slots, but no queue_paid/queue_force.
# Send only card identifiers for the player's own barracks. The host still
# owns the actual queue, money, personnel, cancellation and delivery.
const TAG = 0x42574931
var sent := {}
var received := {}

# Replicas do not always receive made_kinds. Associate one surviving
# member's native network ID with the originating card on the owning team.
const GROUPS=0x42574932
var last_groups={}
var members={}

func send_groups(link,peer,full):
    var session=link.units.session
    var team=link.ng.team_of_peer(peer)
    if not session.owns(team):return
    var rows={}
    for squad in session.game.squads:
        if not is_instance_valid(squad) or squad.team!=team:continue
        var group=squad.get_meta(&"bw_squad","")
        if not session.barracks_cards.has(group):continue
        for brain in squad.members:
            if not is_instance_valid(brain) or not is_instance_valid(brain.body) or brain.body.dead:continue
            var id=link.ng.id_of(brain.body)
            if id<=0:continue
            rows[id]=link.PURCHASES.find(group)
            break
    if not full and last_groups.get(peer)==rows:return
    last_groups[peer]=rows
    var packet=link.net.packet(link.STATE)
    packet.put_u32(GROUPS)
    packet.put_u16(rows.size())
    for id in rows:
        packet.put_u32(id)
        packet.put_u8(rows[id])
    link.net.send(packet,peer,false)

func receive_groups(link,packet):
    var count=packet.get_u16()
    if packet.get_available_bytes()!=5*count:return
    var rows={}
    for i in count:
        var id=packet.get_u32()
        var index=packet.get_u8()
        if index<link.VARIANTS.size() or index>=link.PURCHASES.size():return
        rows[id]=link.PURCHASES[index]
    members=rows
    apply_groups(link)

func apply_groups(link):
    if members.is_empty():return
    var session=link.units.session
    for squad in session.game.squads:
        if not is_instance_valid(squad) or squad.has_meta(&"bw_squad") or not session.owns(squad.team):continue
        for brain in squad.members:
            if not is_instance_valid(brain) or not is_instance_valid(brain.body):continue
            var key=members.get(link.ng.id_of(brain.body))
            if key:
                squad.set_meta(&"bw_squad",key)
                break

func send_queues(link,peer,full):
    var session=link.units.session
    var team=link.ng.team_of_peer(peer)
    if not session.owns(team):return
    var owner=link.ng.force_of_peer(peer)
    var rows={}
    for site in session.game.supply.facilities:
        if not session.guard.rules.eligible(site,team,owner) or site.queue.is_empty():continue
        var ids=PackedByteArray()
        ids.resize(site.queue.size())
        var found=false
        for i in site.queue.size():
            for group in session.barracks_cards.values():
                if not group.rules.matches(site,i,group.ID):continue
                ids[i]=link.PURCHASES.find(group.ID)
                found=true
                break
        if found:rows[link._position(site)]=ids
    if not full and sent.get(peer)==rows:return
    sent[peer]=rows
    var packet=link.net.packet(link.STATE)
    packet.put_u32(TAG)
    packet.put_u16(rows.size())
    for pos in rows:
        packet.put_float(pos.x)
        packet.put_float(pos.y)
        packet.put_u16(rows[pos].size())
        packet.put_data(rows[pos])
    link.net.send(packet,peer,false)

func receive(packet):
    var rows={}
    var count=packet.get_u16()
    for i in count:
        if packet.get_available_bytes()<10:return
        var pos=Vector2(packet.get_float(),packet.get_float())
        var size=packet.get_u16()
        if not pos.is_finite() or size==0 or size>packet.get_available_bytes():return
        rows[pos]=packet.get_data(size)[1]
    if packet.get_available_bytes()==0:received=rows

func matches(link,site,i,id):
    var at=link._position(site)
    for pos in received:
        if pos.distance_squared_to(at)>=1.0:continue
        var ids=received[pos]
        # A native snapshot can arrive one frame before its identification.
        return ids.size()==site.queue.size() and ids[i]==link.PURCHASES.find(id)
    return false

extends RefCounted

# Native clients receive the six-person slot, but no queue_paid/queue_force.
# Send only card identifiers for the player's own barracks. The host still
# owns the actual queue, money, personnel, cancellation and delivery.
const TAG = 0x42574931
var sent := {}
var received := {}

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

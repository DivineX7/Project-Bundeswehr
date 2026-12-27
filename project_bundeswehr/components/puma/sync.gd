extends RefCounted

# A complete baseline on join; subsequent messages carry only changed rows.
# The opposing team receives no ammo or reload information. Only local,
# visible replicas can play a flash. No packet can initiate a gameplay shot.
const TAG=0x50554D41
const BYTES=18
var sent={}
var next_send=0
var refresh=0
var peers=[]
var remote={}
var applied={}

func tick(link,rigs,dt):
    if link.net.is_client():
        for rig in rigs.values():
            if is_instance_valid(rig) and is_instance_valid(rig.source):
                _apply(link.ng.id_of(rig.source),rig,dt)
        return
    if not link.net.is_host():return
    var now=Time.get_ticks_msec()
    if now<next_send:return
    next_send=now+64
    var live=[]
    for peer in link.net.clients:
        if link.net.clients[peer].stage==link.net.Stage.LIVE:live.append(peer)
    var full=now>=refresh or live!=peers
    peers=live
    if live.is_empty():
        sent.clear()
        return
    var rows={}
    var changed={}
    for rig in rigs.values():
        if not is_instance_valid(rig) or not is_instance_valid(rig.source):continue
        var v=rig.source
        if v.dead or not v.hull_ammo:continue
        var id=link.ng.id_of(v)
        if id<=0:continue
        var a=v.hull_ammo
        var row=[v.team,v.bw_shots.duplicate(),v._mg_belt,a.stow,v._mg_reload>0,v.bw_belt,v.bw_spare,v.bw_belt==0 and v.bw_rest>0,a.tows,v.bw_last_tube]
        rows[id]=row
        if full or sent.get(id)!=row:changed[id]=row
    if full:refresh=now+3000
    var cleared=not sent.is_empty() and rows.is_empty()
    sent=rows
    if changed.is_empty() and not cleared and (not full or rows.is_empty()):return
    for peer in live:
        var team=link.ng.team_of_peer(peer)
        var b=link.net.packet(link.STATE)
        b.put_u32(TAG)
        b.put_u8(int(full or cleared))
        b.put_u16(changed.size())
        for id in changed:
            var r=changed[id]
            b.put_u32(id)
            for shots in r[1]:b.put_u16(shots)
            var own=r[0]==team
            b.put_u8(r[2] if own else 0)
            b.put_u16(r[3] if own else 0)
            b.put_u8(r[5] if own else 0)
            b.put_u16(r[6] if own else 0)
            b.put_u8(r[8] if own else 0)
            var flags=(1 | (int(r[4])<<1) | (int(r[7])<<2)) if own else 0
            # After a partial resupply the next missile can use tube A again.
            b.put_u8(flags | ((r[9]-2)<<3))
        link.net.send(b,peer,false)

func receive(b):
    if b.get_available_bytes()<3:return
    var full=b.get_u8()
    var count=b.get_u16()
    if full>1 or b.get_available_bytes()!=BYTES*count:return
    var rows={}
    for i in count:
        var id=b.get_u32()
        var shots=[b.get_u16(),b.get_u16(),b.get_u16()]
        var belt=b.get_u8()
        var stow=b.get_u16()
        var mg=b.get_u8()
        var spare=b.get_u16()
        var missiles=b.get_u8()
        var mask=b.get_u8()
        if not id or rows.has(id) or belt>30 or stow>330 or mg>200 or spare>1800 or missiles>2 or mask>15:return
        var ammo=[belt,stow,bool(mask&2),mg,spare,bool(mask&4),missiles] if mask&1 else []
        rows[id]=[shots,ammo,2+(mask>>3)]
    if full:
        remote=rows
        for id in applied.keys():
            if not rows.has(id):applied.erase(id)
    else:remote.merge(rows,true)

func _apply(id,rig,dt):
    if not remote.has(id):return
    var row=remote[id]
    var v=rig.source
    if not row[1].is_empty():
        if v.get_meta(&"bw_puma_readout",[])!=row[1]:v.set_meta(&"bw_puma_readout",row[1])
        rig.set_missiles(row[1][6])
    elif v.has_meta(&"bw_puma_readout"):
        v.remove_meta(&"bw_puma_readout")
    if not applied.has(id) or applied[id][0]!=v.get_instance_id():
        applied[id]=[v.get_instance_id(),row[0].duplicate(),0.]
        return
    var state=applied[id]
    if not rig.active or v.dead:
        state[1]=row[0].duplicate()
        state[2]=0.
        return
    state[2]=maxf(0.,state[2]-dt)
    for i in 3:
        var diff=(row[0][i]-state[1][i])&65535
        if diff==0:continue
        if i==1 and diff<=3:
            if state[2]>0.:continue
            state[2]=.075
            state[1][i]=(state[1][i]+1)&65535
        else:state[1][i]=row[0][i]
        rig.fire(i if i<2 else row[2])

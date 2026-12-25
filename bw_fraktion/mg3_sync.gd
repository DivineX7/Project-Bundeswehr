extends Node

# The native vehicle snapshot has no field for the Marder's second belt.
# Only send its state to LIVE members of the owning side. Clients never fire.
const KIND := 116
const TAG := 0x42574D33
const ROW_BYTES := 12
var net
var game_net
var last := {}
var next_tick := 0
var refresh := 0

func _ready():
    game_net=get_parent().game.net_game
    net=game_net.get_node_or_null("NetSession")
    if not net or KIND in net.Msg.values() or net.handlers.has(KIND):
        get_parent().api.log_warn("MG3 synchronization unavailable. The message channel is busy or there is no active session.")
        set_process(false)
        return
    net.handlers[KIND]=_receive
    set_process(net.is_host())

func _exit_tree():
    if is_instance_valid(net) and net.handlers.get(KIND)==_receive:
        net.handlers.erase(KIND)

func _process(_delta):
    var now=Time.get_ticks_msec()
    if now<next_tick or not is_instance_valid(net) or not net.is_host():return
    next_tick=now+65
    if net.clients.is_empty() or get_parent().is_queued_for_deletion():return
    # Refresh also covers late joins and clients still building their models.
    if now>=refresh:
        last.clear()
        refresh=now+2000
    var rows={}
    for rig in get_parent().vehicle._rigs.values():
        var v=rig.source
        if not is_instance_valid(v) or v.dead or not rig.get("tuned",false) or v.net_puppet:continue
        var id=game_net.id_of(v)
        if id<0:continue
        var current=[v.bw_belt,v.bw_spare,v.bw_shots,v.bw_belt==0 and v.bw_rest>0]
        if last.get(id)==current:continue
        last[id]=current
        rows.get_or_add(v.team,[]).append([id,current])
    if rows.is_empty():return
    for peer in net.clients:
        if net.clients[peer].stage!=net.Stage.LIVE:continue
        var team=game_net.team_of_peer(peer)
        if not rows.has(team):continue
        var packet=net.packet(KIND)
        packet.put_u32(TAG)
        for row in rows[team]:
            var data=row[1]
            packet.put_u32(row[0])
            packet.put_u8(data[0])
            packet.put_u16(data[1])
            packet.put_u32(data[2])
            packet.put_u8(int(data[3]))
        net.send(packet,peer,false)

func _receive(sender,b):
    if sender!=1 or not net.is_client() or get_parent().is_queued_for_deletion():return
    var size=b.get_available_bytes()
    if size<4+ROW_BYTES or (size-4)%ROW_BYTES!=0 or b.get_u32()!=TAG:return
    var vehicles={}
    for rig in get_parent().vehicle._rigs.values():
        var v=rig.source
        if is_instance_valid(v) and not v.dead and rig.get("tuned",false) and v.net_puppet:
            vehicles[game_net.id_of(v)]=v
    while b.get_available_bytes()>=ROW_BYTES:
        var id=b.get_u32()
        var belt=b.get_u8()
        var spare=b.get_u16()
        var shots=b.get_u32()
        var loading=b.get_u8()
        var v=vehicles.get(id)
        if v==null or belt>200 or spare>800 or loading>1 or shots<v.bw_shots:continue
        var fresh=last.has(id) and shots>v.bw_shots
        last[id]=true
        v.bw_belt=belt
        v.bw_spare=spare
        v.bw_shots=shots
        v.bw_rest=float(loading)
        if fresh and v.is_visible_in_tree():
            v.bw_light=0.055
            v.bw_new_flash=true
            if v.bw_sound.is_valid():v.bw_sound.call("MG3")

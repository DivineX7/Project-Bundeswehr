extends Node

# The stock M119 snapshot omits the PzH's independently animated pivots
# and loader clock. Only replicate visual state to the owning side.
const KIND = 119
const TAG = 0x505A4801
const ROW_BYTES = 24
var net
var ng
var part
var next_send := 0
var refresh := 0
var last := {}

func _ready():
    var session = get_parent()
    part = session.fleet.parts[Vehicle.Kind.ARTILLERY]
    ng = session.game.net_game
    net = ng.get_node_or_null("NetSession")
    if not net or KIND in net.Msg.values() or net.handlers.has(KIND):
        session.api.log_warn("PzH-Synchronisierung nicht verfügbar")
        set_process(false)
        return
    net.handlers[KIND] = _receive
    set_process(net.is_host())

func _exit_tree():
    if is_instance_valid(net) and net.handlers.get(KIND)==_receive:
        net.handlers.erase(KIND)

func _active():
    return is_instance_valid(part) and not get_parent().is_queued_for_deletion()

func _process(_dt):
    var now = Time.get_ticks_msec()
    if now<next_send or not _active() or not is_instance_valid(net) or not net.is_host():return
    next_send = now+65
    if net.clients.is_empty():return
    if now>=refresh:
        last.clear()
        refresh = now+1000
    var rows = {}
    for r in part.rigs.values():
        if not part._valid(r) or r.v.net_puppet:continue
        var id = ng.id_of(r.v)
        if id<=0:continue
        var data = [wrapf(r.heading,-PI,PI),r.turret.rotation.y,r.pitch_pivot.rotation.x,part.reload_left(r),r.v.launcher.fired]
        if last.get(id)==data:continue
        last[id] = data
        rows.get_or_add(r.v.team,[]).append([id,data])
    if rows.is_empty():return
    for peer in net.clients:
        if net.clients[peer].stage!=net.Stage.LIVE:continue
        var team = ng.team_of_peer(peer)
        if not rows.has(team):continue
        var packet = net.packet(KIND)
        packet.put_u32(TAG)
        for row in rows[team]:
            packet.put_u32(row[0])
            for i in 4:packet.put_float(row[1][i])
            packet.put_u32(row[1][4])
        net.send(packet,peer,false)

func _receive(sender,b):
    if sender!=1 or not net.is_client() or not _active():return
    var size = b.get_available_bytes()
    if size<4+ROW_BYTES or (size-4)%ROW_BYTES!=0 or b.get_u32()!=TAG:return
    var rigs = {}
    for r in part.rigs.values():
        if part._valid(r) and r.v.net_puppet:rigs[ng.id_of(r.v)] = r
    while b.get_available_bytes()>=ROW_BYTES:
        var r = rigs.get(b.get_u32())
        var heading = b.get_float()
        var yaw = b.get_float()
        var pitch = b.get_float()
        var left = b.get_float()
        var fired = b.get_u32()
        if not r or not (absf(heading)<3.15 and absf(yaw)<3.15 and absf(pitch)<=1.49 and left>=0 and left<600):continue
        var first = not r.has("remote")
        var shot = not first and fired>r.remote.fired
        r.remote = {"heading":heading,"yaw":yaw,"pitch":pitch,"left":left,"fired":fired}
        if first or shot:
            part.apply_remote(r,0.0,true)
        if shot:r.recoil = 0.36

extends SceneTree

# Run with Godot --headless --path tools --script wiesel_network_test.gd
# The wire format uses real StreamPeerBuffers. No game files needed here.
class Session extends Node:
    const Msg={"HELLO":1}
    const Stage={"LIVE":4}
    var handlers={}
    var clients={42:{"stage":4}}
    var server=false
    var dest
    var sent=0
    func is_host():return server
    func is_client():return not server
    func packet(kind):
        var b=StreamPeerBuffer.new()
        b.put_u8(kind)
        return b
    func send(b,peer,snapshot):
        assert(not snapshot and peer==(42 if server else 1))
        sent+=1
        b.seek(0)
        var kind=b.get_u8()
        dest.handlers[kind].call(1 if server else 42,b)

class Transport extends Node:
    var team=1
    func team_of_peer(peer):return team if peer==42 else -1
    func force_of_peer(peer):return 2 if peer==42 else -1
    func id_of(v):return v.net_id

class Site extends Node3D:
    var queue=[]
    func supplied():return true

class Owner extends Node:
    var session
    var game
    var supply
    var rules
    var registry
    var sandbox_mode=false
    var net_game=Transport.new()
    var vehicles=[]
    var facilities=[]
    var requests=[]
    var cooldown=0
    var channel=Session.new()
    var choice=""
    func _init():
        game=self
        session=self
        supply=self
        rules=self
        registry=self
        add_child(net_game)
        channel.name="NetSession"
        net_game.add_child(channel)
        var site=Site.new()
        add_child(site)
        site.position=Vector3(10,0,20)
        facilities.append(site)
    func owns(team):return team==1
    func eligible(site,team,force):return site==facilities[0] and team==1 and force==2
    func submit(site,id,team,owner,cancel):
        requests.append([site,id,team,owner,cancel])
    func configure(id,_v):
        choice=id
        return true

class Hull extends Node:
    var net_id=900
    var team=1
    var kind=9
    var dead=false
    var hull_ammo={"stow":370}
    var _mg_belt=30
    var _mg_reload=0.0

func _initialize():
    run.call_deferred()

func run():
    var source=FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../project_bundeswehr/components/wiesel/sync.gd"))
    var script=GDScript.new()
    script.source_code=source.replace("Vehicle.Kind.BRADLEY","9")
    assert(script.reload()==OK)
    var host=Owner.new()
    var client=Owner.new()
    root.add_child(host)
    root.add_child(client)
    host.channel.server=true
    host.channel.dest=client.channel
    client.channel.dest=host.channel
    var a=script.new()
    var b=script.new()
    assert(a.setup(host))
    assert(b.setup(client))
    assert(not script.new().setup(host))
    var v=Hull.new()
    host.add_child(v)
    host.vehicles.append(v)
    assert(b.classify(v) and client.choice=="")
    v.net_id=0
    a.tick()
    assert(not b.variants.has(0) and b.classify(v))
    v.net_id=900
    a.next_send=0
    a.tick()
    assert(not b.classify(v))
    var site=host.facilities[0]
    var remote=client.facilities[0]
    for id in a.VARIANTS:
        v.set_meta(&"bw_unit_id",id)
        a.next_send=0
        a.tick()
        assert(b.classify(v) and client.choice==id)
        # Repeated clicks in the same frame are individual factory orders.
        b.request(remote,id,false)
        b.request(remote,id,false)
        b.request(remote,id,true)
        assert(host.requests==[[site,id,1,2,false],[site,id,1,2,false],[site,id,1,2,true]])
        host.requests.clear()
    # A late sandbox join gets all three variants even without new orders.
    host.sandbox_mode=true
    host.channel.clients[42].stage=2
    a.next_send=0
    a.tick()
    b.variants.clear()
    var normal=Hull.new()
    normal.net_id=901
    var mk=Hull.new()
    mk.net_id=902
    mk.set_meta(&"bw_unit_id","bw_wiesel_mk20")
    for item in [normal,mk]:
        host.add_child(item)
        host.vehicles.append(item)
    host.channel.clients[42].stage=4
    a.next_send=0
    a.tick()
    assert(b.variants=={900:2,901:0,902:1})
    assert(not b.classify(normal))
    assert(b.classify(mk) and client.choice=="bw_wiesel_mk20")
    assert(b.classify(v) and client.choice=="bw_wiesel_tow")
    assert(b.remote_ammo=={902:{"belt":30,"reserve":370,"changing":false}})
    var other=Hull.new()
    other.net_id=903
    other.set_meta(&"bw_unit_id","bw_wiesel_mk20")
    host.add_child(other)
    host.vehicles.append(other)
    a.next_send=0
    a.tick()
    var sent=host.channel.sent
    a.next_send=0
    a.tick()
    assert(host.channel.sent==sent)
    for data in [[29,370,false],[0,370,true],[30,340,false],[10,0,false],[0,0,false],[30,370,false]]:
        mk._mg_belt=data[0]
        mk.hull_ammo.stow=data[1]
        mk._mg_reload=1.0 if data[2] else 0.0
        a.next_send=0
        a.tick()
        assert(b.mk20_readout(mk)=={"belt":data[0],"reserve":data[1],"changing":data[2]})
        assert(b.mk20_readout(other)=={"belt":30,"reserve":370,"changing":false})
        assert(not b.mk20_readout(v) and not b.mk20_readout(normal))
    # Reject incomplete updates, out-of-range values and non-host senders.
    for fields in [[1,2,30,370,0],[1,1,31,370,0],[1,1,30,390,0],[1,1,30,340,2],[42,1,30,340,0]]:
        var packet=StreamPeerBuffer.new()
        packet.put_u32(a.MK20_AMMO)
        packet.put_u8(1)
        packet.put_u16(fields[1])
        packet.put_u32(mk.net_id)
        packet.put_u8(fields[2])
        packet.put_u16(fields[3])
        packet.put_u8(fields[4])
        packet.seek(0)
        b._state(fields[0],packet)
        assert(b.remote_ammo.size()==2 and b.mk20_readout(mk).reserve==370)
    other.dead=true
    a.refresh=0
    a.next_send=0
    a.tick()
    assert(b.remote_ammo.size()==1 and not b.mk20_readout(other))
    host.net_game.team=0
    a.refresh=0
    a.next_send=0
    a.tick()
    assert(b.remote_ammo.is_empty())
    host.net_game.team=1
    a.last_order.clear()
    b.request(remote,a.VARIANTS[0],false)
    assert(host.requests.is_empty())
    host.sandbox_mode=false
    host.channel.clients[42].stage=2
    a.last_order.clear()
    b.request(remote,a.VARIANTS[0],false)
    assert(host.requests.is_empty())
    host.channel.clients[42].stage=4
    remote.position.x+=10
    b.request(remote,a.VARIANTS[0],false)
    assert(host.requests.is_empty())
    var bad=StreamPeerBuffer.new()
    bad.put_u32(a.TAG)
    bad.put_u8(1)
    bad.put_u16(33)
    bad.put_u16(0)
    bad.seek(0)
    b._state(1,bad)
    assert(b.variants[900]==2)
    a.close()
    b.close()
    assert(host.channel.handlers.is_empty() and client.channel.handlers.is_empty())
    host.free()
    client.free()
    print("WIESEL_NETWORK_OK")
    quit()

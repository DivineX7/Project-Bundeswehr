extends SceneTree

# Run with Godot --headless --path werkzeug --script wiesel_network_test.gd
# The wire format uses real StreamPeerBuffers. No game files needed here.
class Session extends Node:
    const Msg={"HELLO":1}
    const Stage={"LIVE":4}
    var handlers={}
    var clients={42:{"stage":4}}
    var server=false
    var dest
    func is_host():return server
    func is_client():return not server
    func packet(kind):
        var b=StreamPeerBuffer.new()
        b.put_u8(kind)
        return b
    func send(b,peer,snapshot):
        assert(not snapshot and peer==(42 if server else 1))
        b.seek(0)
        var kind=b.get_u8()
        dest.handlers[kind].call(1 if server else 42,b)

class Transport extends Node:
    func team_of_peer(peer):return 1 if peer==42 else -1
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
    var pending={}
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
    func submit(site,id,team,owner,peer,cancel):
        requests.append([site,id,team,owner,peer,cancel])
    func configure(id,_v):
        choice=id
        return true

class Hull extends Node:
    var net_id=900
    var team=1
    var kind=9
    var dead=false

func _initialize():
    run.call_deferred()

func run():
    var source=FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../bw_fraktion/components/wiesel/sync.gd"))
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
        var price = 300 if id == "bw_wiesel_mk20" else 350
        host.pending[1]={"id":id,"site":site,"team":1,"peer":42,"price":price,"duration":10.0,"left":3.0}
        v.set_meta(&"bw_unit_id",id)
        a.next_send=0
        a.tick()
        assert(b.classify(v) and client.choice==id)
        assert(b.job_for(remote).id==id and b.job_for(remote).mine and b.job_for(remote).left==3.0)
        assert(b.job_for(remote).price == price)
        a.last_order.clear()
        b.request(remote,id,false)
        assert(host.requests.pop_back()==[site,id,1,2,42,false])
        a.last_order.clear()
        b.request(remote,id,true)
        assert(host.requests.pop_back()==[site,id,1,2,42,true])
        host.pending.clear()
        a.next_send=0
        a.tick()
        assert(b.job_for(remote)==null)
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

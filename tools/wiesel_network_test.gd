extends SceneTree

# Run with Godot --headless --path tools --script wiesel_network_test.gd
# The wire format uses real StreamPeerBuffers. No game files needed here.
class Session extends Node:
    const Msg={"HELLO":1,"ORDER":19}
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
    var puma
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
    var bw_shots=[0,0,0]
    var bw_last_tube=2
    var bw_belt=200
    var bw_spare=1800
    var bw_rest=0.
    var net_id=900
    var team=1
    var kind=9
    var dead=false
    var hull_ammo={"stow":370}
    var _mg_belt=30
    var _mg_reload=0.0

func verify_puma(a,b,host,client,v):
    var script=load("res://../project_bundeswehr/components/puma/sync.gd")
    var send=script.new()
    var receive=script.new()
    host.puma={"sync":send}
    client.puma={"sync":receive}
    var rig=Rig.new()
    rig.source=v
    var vehicles={900:rig}
    v.hull_ammo={"stow":330,"tows":2}
    v.bw_shots=[3,65535,0]
    send.tick(a,vehicles,.08)
    receive.tick(b,vehicles,.08)
    assert(rig.events.is_empty())
    assert(v.get_meta(&"bw_puma_readout")==[30,330,false,200,1800,false,2])
    var messages=host.channel.sent
    send.next_send=0
    send.tick(a,vehicles,.08)
    assert(host.channel.sent==messages)
    v.bw_shots=[4,1,1]
    v.bw_belt-=2
    v.hull_ammo.tows=1
    send.next_send=0
    send.tick(a,vehicles,.08)
    receive.tick(b,vehicles,.08)
    receive.tick(b,vehicles,.08)
    assert(rig.events==[0,1,2,1] and rig.left==1)
    assert(v.get_meta(&"bw_puma_readout")[3]==198)
    rig.active=false
    v.bw_shots=[4,2,2]
    send.next_send=0
    send.tick(a,vehicles,.08)
    receive.tick(b,vehicles,.08)
    rig.active=true
    receive.tick(b,vehicles,.08)
    assert(rig.events==[0,1,2,1])
    # A partial reload can select the same physical tube twice.
    v.bw_shots=[4,2,3]
    v.bw_last_tube=3
    send.next_send=0
    send.tick(a,vehicles,.08)
    receive.tick(b,vehicles,.08)
    assert(rig.events.back()==3)
    v.bw_shots=[4,2,4]
    v.bw_last_tube=2
    send.next_send=0
    send.tick(a,vehicles,.08)
    receive.tick(b,vehicles,.08)
    assert(rig.events.back()==2)
    host.net_game.team=0
    send.next_send=0
    send.refresh=0
    send.tick(a,vehicles,.08)
    assert(receive.remote[900][1].is_empty())
    receive.tick(b,vehicles,.08)
    assert(not v.has_meta(&"bw_puma_readout"))
    host.net_game.team=1
    var malformed=StreamPeerBuffer.new()
    malformed.put_u32(send.TAG)
    malformed.put_u8(1)
    malformed.put_u16(1)
    malformed.seek(0)
    b._state(1,malformed)
    assert(receive.remote.has(900))
    send.next_send=0
    send.tick(a,{},.08)
    assert(receive.remote.is_empty() and receive.applied.is_empty())

class Rig:
    var source
    var left=0
    var events=[]
    var active=true
    func fire(which):events.append(which)
    func set_missiles(n):left=n

class SandboxHandStub:
    var bw_sides=[1]
    var issuing_card={}
    var client_stock={}
    var carriers={1:{"":2,"bw_wiesel_mk20":1,"bw_wiesel_tow":3,"bw_puma_s1":5}}
    var sb
    func fighting():return false
    func remaining(t):return carriers[t].duplicate()

func check_sandbox(a,b,host,client):
    host.sandbox_mode=true
    client.sandbox_mode=true
    var hand=SandboxHandStub.new()
    var remote=SandboxHandStub.new()
    hand.sb=hand
    var orders=[]
    var native=func(peer,_packet):orders.append([peer,hand.issuing_card.duplicate()])
    host.channel.handlers[Session.Msg.ORDER]=native
    a.bind_hand(hand)
    b.bind_hand(remote)
    var pending=Hull.new()
    pending.net_id=911
    pending.set_meta(&"bw_carrier","bw_puma_s1")
    host.add_child(pending)
    host.vehicles.append(pending)
    a.next_send=0
    a.tick()
    assert(b.variants[911]==3)
    pending.set_meta(&"bw_unit_id","bw_puma_s1")
    a.next_send=0
    a.tick()
    assert(b.variants[911]==3)
    var forward=host.channel.handlers[Session.Msg.ORDER]
    for id in a.VARIANTS:
        b.select_carrier(id)
        forward.call(13,null)
        forward.call(42,null)
        assert(hand.issuing_card.is_empty())
        forward.call(42,null)
        assert(orders==[[13,{}],[42,{1:id}],[42,{}]])
        orders.clear()
    # Refused click, unloaded peer and a non-Bundeswehr side.
    b.select_carrier(a.VARIANTS[1])
    b.select_carrier("")
    forward.call(42,null)
    host.channel.clients[42].stage=2
    b.select_carrier(a.VARIANTS[1])
    host.channel.clients[42].stage=4
    forward.call(42,null)
    host.net_game.team=0
    b.select_carrier(a.VARIANTS[2])
    forward.call(42,null)
    host.net_game.team=1
    assert(orders==[[42,{}],[42,{}],[42,{}]])
    a._send_stock(42,true)
    assert(remote.client_stock==hand.carriers)
    var sent=host.channel.sent
    a._send_stock(42,false)
    assert(host.channel.sent==sent)
    hand.carriers[1]["bw_puma_s1"]=0
    a._send_stock(42,false)
    assert(host.channel.sent==sent+1 and remote.client_stock==hand.carriers)
    hand.sb=null
    a.close()
    b.close()
    assert(host.channel.handlers[Session.Msg.ORDER]==native)
    host.channel.handlers.erase(Session.Msg.ORDER)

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
    # Bosch keeps both legacy handlers installed for the entire session.
    var legacy=func(_peer,_packet):pass
    var bosch={117:legacy,118:legacy}
    host.channel.handlers=bosch.duplicate()
    client.channel.handlers=bosch.duplicate()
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
    # The new Puma uses number 3. Keep the existing Wiesel indices stable.
    assert(a.VARIANTS==["bw_wiesel_mk20","bw_wiesel_tow","bw_puma_s1"])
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
    assert(b.variants=={900:3,901:0,902:1})
    assert(not b.classify(normal))
    assert(b.classify(mk) and client.choice=="bw_wiesel_mk20")
    assert(b.classify(v) and client.choice=="bw_puma_s1")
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
    assert(b.variants[900]==3)
    verify_puma(a,b,host,client,v)
    check_sandbox(a,b,host,client)
    assert(host.channel.handlers==bosch and client.channel.handlers==bosch)
    host.free()
    client.free()
    print("WIESEL_NETWORK_OK")
    quit()

# Shared only by the two-process DefiladeSE test probes.
extends Node

var net

func start(session, host, port):
    net = session
    process_mode = Node.PROCESS_MODE_ALWAYS
    _connect_pair.call_deferred(host, port)

func _connect_pair(host, port):
    if not host:
        net.join("127.0.0.1", port)
        return
    net.host(port, false)
    if not net.is_host():
        get_tree().quit(1)
        return
    # The runner starts the second game only after the first has booted.
    var path = OS.get_executable_path().get_base_dir().path_join("bw-host-ready")
    var ready = FileAccess.open(path, FileAccess.WRITE)
    if not ready:
        get_tree().quit(1)
        return
    ready.store_line("ready")
    ready.close()

func _process(_delta):
    # Building the map can stall a peer past ENet's default timeout. Adjust
    # only this local test connection, retaining the probe's overall deadline.
    for prop in net.get_script().get_script_property_list():
        var transport = net.get(prop.name)
        if transport is ENetMultiplayerPeer:
            transport = transport.host
        if transport is ENetConnection:
            for peer in transport.get_peers():
                if peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
                    peer.set_timeout(64, 300000, 600000)
                    set_process(false)
                    return

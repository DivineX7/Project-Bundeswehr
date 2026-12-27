extends RefCounted

# A separate field on the normal match offer keeps BLUE vs BLUE unambiguous.
# Only the host chooses. No changes to the faction array or the packet schema.
const KEY = "bw_fraktion_v1"
const SANDBOX_KEY = "bw_sandbox_v1"
const CHILD_ENV = "DEFILADE_BW_FRAKTION_V1"
var api
var net
# ROE looks for a typed NetGame Callable to chain its fingerprint check.
# Keep describe_match out of that search, even before a match exists.
var original_description: Variant = Callable()
var original_fingerprint: Callable
var version := ""
const VERSION_KEY = "bw_fraktion_version"
var direct := 0
var direct_sandbox := 0
const CARRIERS_ENV="DEFILADE_BW_WIESEL_V1"
var direct_counts={}
var lobby_counts={}
var inherited_counts={}

func sandbox_counts():
    if MpSplit.child:return inherited_counts
    return lobby_counts if is_instance_valid(room) and room.in_lobby() else direct_counts

func _read_counts(raw):
    var safe={}
    if raw.is_empty() or raw.length()>2048:return safe
    var data=JSON.parse_string(raw)
    if not data is Dictionary:return safe
    for side in ["0","1"]:
        var row=data.get(side)
        if not row is Array or row.size() not in [3,4]:continue
        if row.all(func(n):return (n is float or n is int) and n>=0 and n<=4096 and int(n)==n):
            safe[side]=row.map(func(n):return int(n))
    var groups=data.get("groups")
    if groups is Dictionary:
        var clean={}
        for side in ["0","1"]:
            var row=groups.get(side)
            if not row is Dictionary:continue
            clean[side]={}
            for id in row:
                var n=row[id]
                if (n is float or n is int) and n>0 and n<=4096 and int(n)==n:
                    clean[side][id]=int(n)
        safe["groups"]=clean
    return safe

var offered := 0
var room_mask := 0
var inherited := 0
var lobby_page
var current_rows
var rows_mask := -1
var rows_owner := false
var army_hooks := []
var army_labels := []
var room
var allowed := false
var child_value := ""

func setup(a):
    api=a
    version=str(api.manifest.get("version","")).strip_edges()
    # New vehicle index 3 shifts barracks orders. Reject mixed lobbies before
    # an old purchase packet can resolve to the wrong unit.
    if not version.is_empty():version+="+puma1"
    # DefiladeSE starts before MpSplit.child_before_build(). Capture now,
    # consume only in the actual split host after the role is known.
    inherited=_read(OS.get_environment(CHILD_ENV))
    inherited_counts=_read_counts(OS.get_environment(CARRIERS_ENV))
    if inherited:
        api.log_info("MP · Received faction selection at startup (%d)." % inherited)
    bind_game(api.get_game())

func _read(value) -> int:
    return int(value) if str(value) in ["1","2","3"] else 0

func bind_game(g):
    if not is_instance_valid(g) or not is_instance_valid(g.net_game):return
    var n=g.net_game.get_node_or_null("NetSession")
    if not is_instance_valid(n) or (is_instance_valid(net) and n==net):return
    _disconnect()
    net=n
    original_description=net.describe_match
    if original_description.is_valid():
        net.describe_match=_describe
    original_fingerprint=net.fingerprint
    if original_fingerprint.is_valid():
        net.fingerprint=_fingerprint
    net.match_offered.connect(_receive)
    net.match_ended.connect(_ended)
    net.closed.connect(_closed)

func _disconnect():
    if is_instance_valid(net):
        if net.describe_match==_describe:net.describe_match=original_description
        if net.fingerprint==_fingerprint:net.fingerprint=original_fingerprint
        net.match_offered.disconnect(_receive)
        net.match_ended.disconnect(_ended)
        net.closed.disconnect(_closed)
    net=null
    original_description=Callable()
    original_fingerprint=Callable()
    _closed("")

func _closed(_reason):
    direct=0
    direct_sandbox=0
    direct_counts={}
    offered=0

func _ended(_reason):
    offered=0

func _receive(desc):
    offered=_read(desc.get(KEY,0))
    if not offered:return
    var required=str(desc.get(VERSION_KEY,""))
    if required!=version or version.is_empty() or not allowed:
        var reason="Bundeswehr · Host version %s, local version %s. Enable the same mod version as the host." % [required if required else "unknown",version if allowed else "disabled"]
        api.log_warn(reason)
        api.notify(reason)
        offered=0
        _decline.call_deferred(net,reason)
        return
    api.log_info("MP · Received Bundeswehr %s from the host (%d)." % [version,offered])

func _decline(session,reason):
    if is_instance_valid(net) and net==session and net.is_client():
        net.stop(reason)

# The game's READY comparison runs on the host even when the joining
# player has no mod. Preserve every stock field, including map checks.
func _fingerprint():
    var fp=original_fingerprint.call()
    if not allowed or not fp is Dictionary:return fp
    var g=api.get_game()
    if not is_instance_valid(g) or teams(g).is_empty():return fp
    fp=fp.duplicate()
    fp["Bundeswehr %s required" % version]=version
    api.log_info("MP · Checking Bundeswehr version %s." % version)
    return fp

# After a split match the owner's NetSession can retain the loopback address.
# SE then reports SoloSplit even when this window is hosting the next match.
func is_lobby_host():
    return (is_instance_valid(net) and net.is_host()
        and is_instance_valid(room) and room.in_lobby() and room.i_am_owner()
        and (room.rts() or room.sandbox()))

func _host_mask(cfg):
    if MpSplit.child:return inherited
    if is_instance_valid(room) and room.in_lobby():return room_mask
    return direct_sandbox if cfg.mode==MatchConfig.Mode.SANDBOX else direct

func _filter(cfg,mask):
    var result=[]
    if not cfg or cfg.mode not in [MatchConfig.Mode.RTS,MatchConfig.Mode.SANDBOX]:return result
    if cfg.mode==MatchConfig.Mode.RTS and cfg.infantry:return result
    for side in range(mini(2,cfg.factions.size())):
        if (mask & (1<<side)) and cfg.factions[side]==Faction.Kind.BLUE:
            result.append(side)
    return result

func _describe():
    var desc=original_description.call()
    if not allowed or not net.is_host() or not desc is Dictionary or desc.is_empty():return desc
    var mask=0
    for side in _filter(api.get_game().cfg,_host_mask(api.get_game().cfg)):
        mask|=1<<side
    if mask:
        desc=desc.duplicate()
        desc[KEY]=mask
        desc[VERSION_KEY]=version
        api.log_info("MP · Match offer includes the Bundeswehr (%d)." % mask)
    return desc

func teams(g):
    if not allowed or not is_instance_valid(net):return []
    if net.is_host():return _filter(g.cfg,_host_mask(g.cfg))
    if net.is_client():return _filter(g.cfg,offered)
    return []

# A split server is a new process launched by the game. Pass the owner's
# lobby choice only within this process tree, never via a shared config file.
func _child(mask):
    if MpSplit.child:return
    var word=str(mask) if mask else ""
    if word==child_value:return
    child_value=word
    if word.is_empty():OS.unset_environment(CHILD_ENV)
    else:OS.set_environment(CHILD_ENV,word)

# Steam rebuilds the match card after every settings change. Bind to the
# current West/East buttons and keep the native colour selector separate.
func _clear_rows():
    for hook in army_hooks:
        var b=hook[0]
        if not is_instance_valid(b) or b.is_queued_for_deletion():continue
        if b.pressed.is_connected(hook[1]):b.pressed.disconnect(hook[1])
        if hook[2].is_valid() and not b.pressed.is_connected(hook[2]):
            b.pressed.connect(hook[2],hook[3])
    army_hooks.clear()
    for rec in army_labels:
        var item=rec[0]
        if is_instance_valid(item) and item.get(rec[1])==rec[3]:
            item.set(rec[1],rec[2])
            item.queue_redraw()
    army_labels.clear()
    current_rows=null

func _rename(item,prop,word="BUNDESWEHR"):
    army_labels.append([item,prop,item.get(prop),word])
    item.set(prop,word)
    item.queue_redraw()

# NLD's separate lobby row can also claim BLUE. Its agreed list already
# excludes incompatible lobbies. Never change the other mod's lobby fields.
func _nld_mask():
    if not api:return 0
    var nld=api.get_se().mods.get("nld_army",{}).get("instance")
    var wire=nld.get("wire") if is_instance_valid(nld) else null
    var teams=wire.get("_agreed") if is_instance_valid(wire) else null
    if not teams is Array:return 0
    return int(0 in teams)+2*int(1 in teams)

func _lobby_mask():
    if room.sandbox():return _read(room.rts_data(SANDBOX_KEY))
    return _read(room.rts_data(KEY)) & ~_nld_mask()

func _army_pressed(side,b,stock):
    if not allowed or not is_instance_valid(room) or not room.in_lobby() or not room.i_am_owner():return
    if not room.rts() or not is_instance_valid(current_rows) or b.get_parent()!=current_rows:return
    var armies=RtsLobby.armies(room)
    if side>=armies.size():return
    var bit=1<<side
    var mask=_read(room.rts_data(KEY))
    # BUNDESWEHR sits between REBELS and BLUE in both directions. Only
    # the step between BUNDESWEHR and BLUE leaves the native army unchanged.
    var backwards=StepWay.way<0
    if _nld_mask() & bit:
        stock.call()
        if not (mask & bit):return
        mask &= ~bit
    elif armies[side]==Faction.Kind.BLUE and (mask & bit):
        if backwards:stock.call()
        mask &= ~bit
    elif armies[side]==Faction.Kind.BLUE and backwards:
        mask |= bit
    elif armies[side]==Faction.Kind.REBELS and not backwards:
        stock.call()
        if RtsLobby.armies(room)[side]!=Faction.Kind.BLUE:return
        mask |= bit
    else:
        stock.call()
        return
    room.set_rts_data(KEY,str(mask))
    room_mask=mask & ~_nld_mask()
    _child(room_mask)
    _refresh_rows()

# The stock sandbox editor commits both armies with DONE.
func sandbox_host(lobby_mode):
    if not allowed:return false
    if lobby_mode:
        return is_instance_valid(room) and room.in_lobby() and room.sandbox() and room.i_am_owner()
    return is_instance_valid(net) and net.is_host()

func save_sandbox(lobby_mode,mask,counts):
    if not sandbox_host(lobby_mode):return
    if lobby_mode:
        lobby_counts=counts.duplicate(true)
        room.set_rts_data(SANDBOX_KEY,str(mask))
        room.set_rts_data("bw_wiesel",JSON.stringify(counts))
        OS.set_environment(CARRIERS_ENV,JSON.stringify(counts))
        room_mask=mask
        _child(mask)
    else:
        direct_sandbox=mask
        direct_counts=counts.duplicate(true)

func _sandbox_summary(rows,mask):
    if not mask or not room.i_am_owner():return
    var summary=SandboxLobby.summary()
    var fields=summary.split("·")
    if fields.size()<3:return
    for side in [0,1]:
        var i=fields.size()-2+side
        if mask & (1<<side) and fields[i].strip_edges().begins_with("BLUE "):
            fields[i]=fields[i].replace("BLUE ","BUNDESWEHR ")
    for label in rows.find_children("*","Label",true,false):
        if label.text==summary:
            _rename(label,"text","·".join(fields))
            return

func _refresh_rows():
    if not is_instance_valid(lobby_page) or not is_instance_valid(room) or not allowed:return
    if not room.in_lobby() or not (room.rts() or room.sandbox()):return
    var rows=lobby_page.get("_match_rows")
    if not is_instance_valid(rows):return
    var mask=_lobby_mask()
    var mine=room.i_am_owner()
    if is_instance_valid(current_rows) and current_rows==rows and rows_mask==mask and rows_owner==mine:return
    _clear_rows()
    current_rows=rows
    rows_mask=mask
    rows_owner=mine
    if room.sandbox():
        _sandbox_summary(rows,mask)
        return
    var armies=RtsLobby.armies(room)
    for b in rows.get_children():
        if not b is Button:continue
        var side=["WEST","EAST"].find(b.text.strip_edges().to_upper())
        if side<0 or side>=armies.size():continue
        var bw=armies[side]==Faction.Kind.BLUE and (mask & (1<<side))
        if bw:
            if b.get_child_count()>0 and b.get_child(0) is Label:_rename(b.get_child(0),"text")
            for panel in lobby_page._body.find_children("*","MarginContainer",true,false):
                if panel.get("label")==b.text.to_upper() and panel.get("aside")=="BLUE":
                    _rename(panel,"aside")
        if not mine or b.disabled or armies[side] not in [Faction.Kind.BLUE,Faction.Kind.REBELS]:continue
        var callbacks=b.pressed.get_connections()
        if callbacks.size()!=1:continue
        var old=callbacks[0]
        var action=_army_pressed.bind(side,b,old.callable)
        army_hooks.append([b,action,old.callable,old.flags])
        b.pressed.disconnect(old.callable)
        b.pressed.connect(action)

func _watch_page(page):
    if page==null and lobby_page==null:return
    if is_instance_valid(lobby_page) and page==lobby_page:
        _refresh_rows()
        return
    if is_instance_valid(lobby_page) and lobby_page.rebuilt.is_connected(_refresh_rows):
        lobby_page.rebuilt.disconnect(_refresh_rows)
    _clear_rows()
    lobby_page=page
    if is_instance_valid(page):
        page.rebuilt.connect(_refresh_rows)
        _refresh_rows()

func menu_tick(g):
    var m=g.tester_menu
    if not is_instance_valid(m):return
    var page=m.get("_lobby_page")
    room=page.lobby if is_instance_valid(page) and is_instance_valid(page.get("lobby")) else NetLobby.i
    var linked=is_instance_valid(room) and room.in_lobby()
    var supported=linked and (room.rts() or room.sandbox())
    var showing=is_instance_valid(page) and page.is_visible_in_tree()
    _watch_page(page if allowed and supported and showing else null)
    if supported:
        if room.sandbox() and room.i_am_owner():
            var saved=_read_counts(str(room.rts_data("bw_wiesel")))
            if saved!=lobby_counts:
                lobby_counts=saved
                OS.set_environment(CARRIERS_ENV,JSON.stringify(saved))
        room_mask=_lobby_mask()
        _child(room_mask if allowed else 0)
        return
    room_mask=0
    _child(0)

func close():
    _watch_page(null)
    _disconnect()
    _child(0)
    if not MpSplit.child:OS.unset_environment(CARRIERS_ENV)
    api=null

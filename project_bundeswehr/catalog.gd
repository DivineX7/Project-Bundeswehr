extends RefCounted

# One-time snapshot of BLUE unit slots in Defilade 0.1.256. Buildings,
# defences, map restrictions, technology, queues and team discounts stay native.
const T = CommandLayer.Tool
const PRICES := {
    T.MEDEVAC:42, T.SQ_RIFLES:275, T.SQ_MG:190, T.SQ_AT:145, T.SQ_RECON:420,
    T.SQ_SAPPERS:440, T.SQ_MANPADS:400, T.SQ_MORTARS:440, T.SQ_SNIPERS:600,
    T.SQ_ATGM:700, T.SQ_SUPPORT:60, T.SQ_SF:750,
    T.GRAD:1000, T.APC:227, T.ARTILLERY:1200, T.TRUCK:135, T.HIND:1552, T.AMMO_TRUCK:308,
    T.LEOPARD:1220, T.BRADLEY:750, T.AIRSTRIKE:2000, T.SAM:400, T.BRIDGE_TANK:240,
    T.BLACKHAWK:1287, T.MAXXPRO:440, T.STRYKER:490, T.EXCAVATOR:320,
    T.JDAM:1500, T.MINE_DROP:2000, T.NAPALM:2000, T.NUKE:15000,
    # The AI can price individual roles before selecting a squad card.
    T.RIFLEMAN:34, T.GUNNER:45, T.MEDIC:42, T.MARKSMAN:62, T.DRONE:102,
    T.MORTAR:125, T.ROCKET:56, T.ENGINEER:45, T.MANPADS:140, T.ATGM:700, T.RECON:300
}
const FIXED := [T.GRAD,T.BRADLEY,T.TRUCK,T.AMMO_TRUCK,T.SQ_ATGM,T.ATGM,T.JDAM,T.NAPALM,T.NUKE]

const SHOP := [
    T.MEDEVAC,T.SQ_RIFLES,T.SQ_MG,T.SQ_AT,T.SQ_RECON,T.SQ_SAPPERS,T.SQ_MANPADS,
    T.SQ_MORTARS,T.SQ_SNIPERS,T.SQ_ATGM,T.SQ_SUPPORT,T.SQ_SF,
    T.APC,T.ARTILLERY,T.GRAD,T.TRUCK,T.HIND,T.AMMO_TRUCK,T.LEOPARD,T.BRADLEY,T.AIRSTRIKE,
    T.SAM,T.BRIDGE_TANK,T.BLACKHAWK,T.MAXXPRO,T.STRYKER,T.EXCAVATOR,
    T.JDAM,T.MINE_DROP,T.NAPALM,T.NUKE
]
const AI := [
    T.RIFLEMAN,T.GUNNER,T.MEDIC,T.MARKSMAN,T.DRONE,T.MORTAR,T.ROCKET,T.ENGINEER,
    T.MANPADS,T.ATGM,T.RECON,T.MEDEVAC,T.SQ_RIFLES,T.SQ_MG,T.SQ_AT,T.SQ_RECON,
    T.SQ_SAPPERS,T.SQ_MANPADS,T.SQ_MORTARS,T.SQ_SNIPERS,T.SQ_ATGM,T.SQ_SUPPORT,T.SQ_SF,
    T.APC,T.ARTILLERY,T.GRAD,T.TRUCK,T.HIND,T.AMMO_TRUCK,T.LEOPARD,T.BRADLEY,T.AIRSTRIKE,
    T.SAM,T.BRIDGE_TANK,T.BLACKHAWK,T.MAXXPRO,T.STRYKER,T.EXCAVATOR,
    T.JDAM,T.MINE_DROP,T.NAPALM,T.NUKE
]

var sides := []
var shop := SHOP.duplicate()
var ai := AI.duplicate()
var prices := PRICES.duplicate()
var native_tools = T.values()
var custom_command := false
var custom_commander := false
var commands
var commander
var supply
var adapter
var wiesel
var barracks_cards := {}
var shared_tools := {}
var names := {}
var notes := {}
var sidebar

# The RTS buttons ask the sidebar directly. The command layer has a
# separate query for the wheel and shortcuts. Filter both in the same way.
class Sidebar extends RtsSidebar:
    var bw
    func _queue_state(tool:int) -> Dictionary:
        if not bw or not bw.filters(_team,tool):return super._queue_state(tool)
        var changed=bw.hide_orders(_team,tool)
        var result=super._queue_state(tool)
        bw.restore_orders(changed)
        return result

func bind_sidebar(bar):
    if is_instance_valid(sidebar) and sidebar==bar:return
    if is_instance_valid(sidebar) and sidebar.get_script()==Sidebar and sidebar.bw==self:
        adapter.swap(sidebar,RtsSidebar,RtsSidebar)
    sidebar=null
    if is_instance_valid(bar) and bar.get_script()==RtsSidebar:
        adapter.swap(bar,RtsSidebar,Sidebar)
        bar.bw=self
        sidebar=bar
        # The sidebar can cache the stock tool list before Shop is attached.
        # Refresh it once so the first tab switch already uses the faction list.
        if bar._built and bar._team in sides:
            bar._refresh(true)

func filters(team,tool):
    return team in sides and shared_tools.has(tool)

# Only mask the queried slot. A mixed queue can contain both custom
# engineer and rifle orders, and cancellation can shift every index.
const HIDDEN = 219
func hide_orders(team,tool):
    var changed={}
    var groups=shared_tools[tool]
    var slot=groups[0].slot
    for site in supply.facilities:
        if not is_instance_valid(site) or site.team!=team or site.kind!=Facility.Kind.BARRACKS:continue
        for i in site.queue.size():
            if site.queue[i]!=slot:continue
            for group in groups:
                if not group.rules.matches(site,i,group.ID):continue
                changed[site]=group.slot
                site.queue[i]=HIDDEN
                break
    return changed

func restore_orders(changed):
    for site in changed:
        for i in site.queue.size():
            if site.queue[i]==HIDDEN:site.queue[i]=changed[site]

class Prices extends SupplyNet:
    var bw
    func jets_ready(team:int) -> int:
        if bw and team in bw.sides:return 0
        return super.jets_ready(team)

    func take_jet(team:int) -> bool:
        if bw and team in bw.sides:return false
        return super.take_jet(team)

    func cancel_unit(team:int,t:int) -> Vector2:
        if not bw or not bw.filters(team,t):return super.cancel_unit(team,t)
        var changed=bw.hide_orders(team,t)
        var result=super.cancel_unit(team,t)
        bw.restore_orders(changed)
        ArmyCap.forget(team)
        MenCap.forget(team)
        return result
    func unit_price(t: int, tool: int) -> float:
        if bw and t in bw.sides and bw.prices.has(tool):
            var base:float=bw.prices[tool]
            return base if tool in FIXED else roundf(base*price_factor(t))
        return super.unit_price(t,tool)


    # A BLUE factory would resolve a requested rocket launcher to a howitzer.
    # Limit the native lookup to this one synchronous BW factory dispatch.
    func _produce(who:Node,kind:int,unit:int) -> void:
        if bw and kind==Facility.Kind.BARRACKS and is_instance_valid(who) and who.team in bw.sides:
            for group in bw.barracks_cards.values():
                if not group.delivery(who,unit):continue
                # Preserve native rally, ownership and squad bookkeeping.
                var i=SquadCards.index_of_tool(T.SQ_RIFLES)
                var book=SquadCards.def(i)
                var original=book.men_i
                var roles=original.duplicate()
                roles.resize(group.roster.size())
                for j in group.roster.size():roles[j]=group.roster[j]
                var squads=group.session.game.squads
                var first=squads.size()
                book.men_i=roles
                super._produce(who,kind,SquadCards.unit_of(i))
                book.men_i=original
                for j in range(first,squads.size()):
                    var squad=squads[j]
                    if is_instance_valid(squad) and squad.team==who.team:group.delivered(squad)
                group.rules.invalidate(who.team)
                return
        if bw and kind==Facility.Kind.FACTORY and is_instance_valid(who) and who.team in bw.sides:
            if bw.wiesel.produce(who,unit):return
        if bw and is_instance_valid(who) and who.team in bw.sides and kind==Facility.Kind.FACTORY and unit==Vehicle.Kind.GRAD and unit not in Faction.ROSTER[Faction.Kind.BLUE]:
            var stock=Faction.ROSTER[Faction.Kind.BLUE]
            var extended=stock.duplicate()
            extended.append(Vehicle.Kind.GRAD)
            Faction.ROSTER[Faction.Kind.BLUE]=extended
            super._produce(who,kind,unit)
            Faction.ROSTER[Faction.Kind.BLUE]=stock
            return
        super._produce(who,kind,unit)

class Shop extends CommandLayer:
    var bw
    func queue_state(t:int) -> Dictionary:
        if not bw or not bw.filters(team,t):return super.queue_state(t)
        var changed=bw.hide_orders(team,t)
        var result=super.queue_state(t)
        bw.restore_orders(changed)
        return result
    func tool_hull(t:int) -> int:
        if bw and team in bw.sides and t==Tool.GRAD:return Vehicle.Kind.GRAD
        return super.tool_hull(t)

    # SU35 is the native gun strike on both sides. Support actions can
    # bypass unit_tool() and enter targeting directly from a shortcut.
    func _excluded(t:int) -> bool:
        if bw and bw.custom_command and t not in bw.native_tools:return false
        return bw and team in bw.sides and (t==Tool.SU35 or (unit_tool(t) and t not in bw.shop))

    func tool_available(t:int) -> bool:
        if bw and team in bw.sides and t==Tool.GRAD:return t in bw.shop
        if _excluded(t):return false
        return super.tool_available(t)

    func _begin_jet() -> void:
        if not _excluded(Tool.SU35):super._begin_jet()

    func _commit_jet(at:Vector3) -> void:
        if not _excluded(Tool.SU35):super._commit_jet(at)

    func ring_items() -> Array:
        var items=super.ring_items()
        if not bw or team not in bw.sides:return items
        # Keep live locks, hotkeys and queue information. Select the unit
        # cards from our own list in menu order, including conditional slots.
        var by_tool={}
        var result=[]
        var extra=[]
        for item in items:
            if item.get("tool")==T.SU35:continue
            if item.cat<2:result.append(item)
            elif bw.custom_command and item.get("tool") not in bw.native_tools:extra.append(item)
            else:by_tool[item.tool]=item
        for t in bw.shop:
            if not by_tool.has(t):continue
            var card=by_tool[t]
            if bw.notes.has(t):
                card=card.duplicate()
                card.name=bw.names.get(t,card.name)
                card.note=bw.notes[t]
            card.was=bw.prices[t]
            result.append(card)
        # A foreign tool ID belongs to the underlying mod, including its price.
        result.append_array(extra)
        return result

    func _buy_unit_now(t:int,play_ring_sound:bool,below:bool) -> bool:
        if _excluded(t):return false
        return super._buy_unit_now(t,play_ring_sound,below)

class Procurement extends RtsCommander:
    var bw
    func _listed(t:int,trainer:int,unit:int) -> bool:
        if not bw or t not in bw.sides:return true
        var slot=_unit_tool(trainer,unit)
        if bw.custom_commander and slot not in bw.native_tools:return true
        # Non-card orders still use the game's own logistics checks.
        return slot<0 or slot in bw.ai

    func _unit_allowed(t:int,trainer:int,unit:int) -> bool:
        return _listed(t,trainer,unit) and super._unit_allowed(t,trainer,unit)

    func _order_unit(t:int,trainer:int,unit:int,hold:float,shed:Node=null) -> bool:
        if not _listed(t,trainer,unit):return false
        return super._order_unit(t,trainer,unit,hold,shed)

# The normal catalog extends the game's classes. When another mod got there
# first, super must reach its actual script, including its state and overrides.
static func overrides(game) -> Dictionary:
    var changed := {}
    for spec in [["supply","SupplyNet","Prices",SupplyNet],
                 ["command","CommandLayer","Shop",CommandLayer],
                 ["rts_commander","RtsCommander","Procurement",RtsCommander]]:
        var obj = game.get(spec[0])
        if spec[0]=="rts_commander" and not is_instance_valid(obj):continue
        var actual = obj.get_script() if is_instance_valid(obj) else null
        if actual != spec[3]:
            var slot = "game.%s (%s)" % [spec[0],spec[1]]
            changed[slot] = {"script":actual, "base":spec[3], "name":spec[1], "hook":spec[2]}
    return changed

func install(game,teams,helper):
    sides=teams.duplicate()
    for group in barracks_cards.values():
        shared_tools.get_or_add(group.native_tool,[]).append(group)
    adapter=helper
    supply=game.supply
    commands=game.command
    commander=game.rts_commander
    var hooks = [[supply,Prices],[commands,Shop]]
    if is_instance_valid(commander):
        hooks.append([commander,Procurement])
    for pair in hooks:
        if not is_instance_valid(pair[0]) or pair[0].get_script()!=pair[1].get_base_script():
            return false
    custom_command=commands.get_script()!=CommandLayer
    custom_commander=is_instance_valid(commander) and commander.get_script()!=RtsCommander
    for pair in hooks:
        var obj = pair[0]
        var hook = pair[1]
        adapter.swap(obj,hook.get_base_script(),hook)
        if obj.get_script()!=hook:
            restore()
            return false
        obj.bw=self
    bind_sidebar(commands.get("_rts_sidebar"))
    return true

func restore():
    bind_sidebar(null)
    shared_tools.clear()
    for hook in [[commander,Procurement],[commands,Shop],[supply,Prices]]:
        var obj=hook[0]
        if is_instance_valid(obj) and obj.get_script()==hook[1] and obj.bw==self:
            var previous = hook[1].get_base_script()
            adapter.swap(obj,previous,previous)

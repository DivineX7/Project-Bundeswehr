extends RefCounted

# Factory order codes only. These never become vehicle kinds or shop tools.
const ORDERS = {"bw_wiesel_mk20":110,"bw_wiesel_tow":111,"bw_puma_s1":112}

# Each producer has its own queue namespace, even on the same team.
var trainer = Facility.Kind.FACTORY
var codes = ORDERS
var filter_order: Callable

func matches(site,i,id):
    if site.queue[i]!=codes[id]:return false
    return not filter_order.is_valid() or filter_order.call(site,i,id)

func quote(game, site, spec: Dictionary, team:int, owner:int) -> Dictionary:
    var net = game.supply
    if team < 0 or Game.faction_of(team) != Faction.Kind.BLUE:
        return {}
    if net.campaign_rules() or net.hunt_rules() or net.survival_rules() or InfantryMode.is_out(spec.tool):
        return {}
    if not Faction.ROSTER[Faction.Kind.BLUE].has(spec.kind):
        return {}
    var price: int = spec.price
    var men: int = spec.crew if SupplyNet.manpower_enabled() else 0
    var reason := ""
    if not eligible(site,team,owner):
        reason = "NEEDS FACTORY"
    elif not site.supplied():
        reason = "NEEDS SUPPLY"
    elif net.balance(team,owner) < price:
        reason = "NOT ENOUGH RESOURCES"
    elif men and not net.has_men(team,men,owner):
        reason = "NOT ENOUGH MANPOWER"
    elif ArmyCap.active(game):
        if not ArmyCap.fits(net,team,ArmyCap.weight_of(site.kind,spec.kind),owner,true):
            reason = "UNIT CAP REACHED"
    elif MenCap.on() and not MenCap.room(net,team,spec.crew,true):
        reason = "MANPOWER CAP REACHED"
    return {"price":price,"men":men,"reason":reason}

func invalidate(team: int):
    ArmyCap.forget(team)
    MenCap.forget(team)

func eligible(site,team,owner) -> bool:
    return is_instance_valid(site) and site.kind == trainer and site.team == team and site.built and site.hp > 0 and SupplyNet.counts_for(site.force,owner)

func factory(game):
    var cmd=game.command
    var net=game.supply
    var want=cmd.selected_facility
    if not eligible(want,cmd.team,cmd.force):want=null
    return net.producer(cmd.team,trainer,true,false,cmd.force,true,want)

func refund(net,team,owner,paid):
    if paid.x>0:net.credit(team,paid.x,owner)
    if paid.y>0:
        net.credit_men(team,roundi(paid.y),owner)
        net.men_bought[team]=int(net.men_bought.get(team,0))-roundi(paid.y)
    invalidate(team)

func enqueue(net,site,id,owner,q):
    var team=site.team
    if not net.spend(team,q.price,owner):return false
    if q.men and not net.spend_men(team,q.men,owner):
        net.credit(team,q.price,owner)
        return false
    var before=site.queue.size()
    site.order(codes[id],q.price,q.men,owner)
    if site.queue.size()==before:
        refund(net,team,owner,Vector2(q.price,q.men))
        return false
    invalidate(team)
    return true

func cancel(net,site,id,owner):
    for i in range(site.queue.size()-1,-1,-1):
        if matches(site,i,id) and site.queue_force[i]==owner:
            var paid=site.cancel_at(i)
            refund(net,site.team,site.cancel_force,paid)
            return true
    return false

# Remove our order codes before the vanilla production handler takes over.
func release(net,sides):
    for site in net.facilities:
        if not is_instance_valid(site) or site.kind!=trainer or site.team not in sides:continue
        for i in range(site.queue.size()-1,-1,-1):
            var id=codes.find_key(site.queue[i])
            if id==null or not matches(site,i,id):continue
            var paid=site.cancel_at(i)
            refund(net,site.team,site.cancel_force,paid)

# Clients receive the queue but no queue_force array. Only use this
# fallback for the UI. The host checks the actual payer in cancel().
func visible_order(site,i,id,owner):
    return matches(site,i,id) and (i>=site.queue_force.size() or site.queue_force[i]==owner)

func cancel_site(game,id):
    var cmd=game.command
    var best=null
    for site in game.supply.facilities:
        if not eligible(site,cmd.team,cmd.force):continue
        for i in site.queue.size():
            if visible_order(site,i,id,cmd.force):
                if site==cmd.selected_facility:return site
                best=site
    return best

func state(game,id):
    var cmd=game.command
    var info={"count":0,"front":false,"running":false,"progress":0.0,"seconds":0,"rate":0.0}
    for site in game.supply.facilities:
        if not eligible(site,cmd.team,cmd.force):continue
        for i in site.queue.size():
            if not visible_order(site,i,id,cmd.force):continue
            info.count+=1
            if i!=0:continue
            var progress=site.progress()
            if info.front and info.progress>=progress:continue
            info.front=true
            info.running=site.supplied()
            info.progress=progress
            var cycle=site.cycle_time()
            info.seconds=ceili((1.0-progress)*cycle)
            # The card advances by this fraction per second between queue updates.
            info.rate=1.0/cycle if info.running and cycle>0.0 else 0.0
    return info

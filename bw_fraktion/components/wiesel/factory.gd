extends RefCounted

func quote(game, site, spec: Dictionary, team:int, owner:int) -> Dictionary:
    var net = game.supply
    if team < 0 or Game.faction_of(team) != Faction.Kind.BLUE:
        return {}
    if net.campaign_rules() or net.hunt_rules() or net.survival_rules() or InfantryMode.is_out(spec.tool):
        return {}
    if not Faction.ROSTER[Faction.Kind.BLUE].has(spec.kind):
        return {}
    var price := maxi(1,roundi(net.unit_price(team,spec.tool)*spec.price_factor))
    var men: int = spec.crew if SupplyNet.manpower_enabled() else 0
    var reason := ""
    if not eligible(site,team,owner):
        reason = "NEEDS FACTORY"
    elif not site.supplied():
        reason = "NEEDS SUPPLY"
    elif not site.queue.is_empty():
        reason = "FACTORY BUSY"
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
    return is_instance_valid(site) and site.kind == Facility.Kind.FACTORY and site.team == team and site.built and site.hp > 0 and SupplyNet.counts_for(site.force,owner)

func factory(game, pending: Dictionary):
    var team=game.command.team
    var owner=game.command.force
    var selected = game.command.selected_facility
    if eligible(selected,team,owner):
        return selected
    var best = null
    var score := -1
    for site in game.supply.facilities:
        if not eligible(site,team,owner):
            continue
        var rank := 0
        if site.supplied():
            rank = 1 if not site.queue.is_empty() else 2
        if pending.has(site.get_instance_id()):
            rank = 3
        if rank > score:
            best = site
            score = rank
    return best

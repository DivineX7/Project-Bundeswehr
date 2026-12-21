extends RefCounted

# IDs are mod-local. Never insert synthetic kinds into native tables.
var definitions := {}

func register_vehicle(spec: Dictionary) -> bool:
    var id = spec.get("id")
    if not id is String or not id.is_valid_identifier() or definitions.has(id):
        return false
    if not spec.get("kind") is int or not spec.get("tool") is int:
        return false
    if not spec.get("price") is int or spec.price <= 0 or spec.get("crew",0) < 1:
        return false
    if not spec.get("fit") is Callable or not spec.fit.is_valid() or not spec.get("title") is String:
        return false
    var entry := spec.duplicate()
    entry.make_read_only()
    definitions[id] = entry
    return true

func configure(id: String, hull) -> bool:
    if not definitions.has(id) or not is_instance_valid(hull) or hull.has_meta(&"bw_unit_id"):
        return false
    var spec: Dictionary = definitions[id]
    if hull.kind != spec.kind:
        return false
    hull.set_meta(&"bw_unit_id", id)
    if spec.fit.call(hull):
        return true
    hull.remove_meta(&"bw_unit_id")
    return false

# Only operate on a freshly spawned hull. Leave all existing vehicles alone.
func purchase(id: String, game, site, team: int, owner: int, price: int, men: int) -> bool:
    if not definitions.has(id) or price <= 0 or men < 0:
        return false
    var net = game.supply
    var spec: Dictionary = definitions[id]
    if not net.spend(team, price, owner):
        return false
    if men and not net.spend_men(team, men, owner):
        net.credit(team, price, owner)
        return false
    var hull = game.spawn_rts_vehicle(team, site.spawn_point(), spec.kind, site)
    if not configure(id, hull):
        if is_instance_valid(hull):
            game.vehicles.erase(hull)
            hull.queue_free()
        net.credit(team, price, owner)
        if men:
            net.credit_men(team, men, owner)
            net.men_bought[team] = int(net.men_bought.get(team,0)) - men
        return false
    hull.force = owner
    hull.men_paid = men
    if site.rally.is_finite():
        game.send_to_rally(hull, site, spec.kind)
    return true

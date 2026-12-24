extends RefCounted

const MAX_RANGE := 350.0
var variants := {}

func _variant(api,base: Script):
    var vanilla = api.load_script("range_native.gd")
    if vanilla and vanilla.get_base_script()==base:
        return vanilla
    return null

func _swap(gun,script: Script):
    var saved := {}
    for field in gun.get_property_list():
        if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            saved[field.name] = gun.get(field.name)
    gun.set_script(script)
    for key in saved:
        if not is_same(gun.get(key),saved[key]):
            gun.set(key,saved[key])

func apply_to(api,r: Dictionary):
    var gun = r.v.launcher
    var base: Script = gun.get_script()
    if not variants.has(base):
        variants[base] = _variant(api,base)
    var variant = variants[base]
    if not variant:
        api.log_warn("PzH: unbekannte Geschützvariante, Reichweite unverändert")
        return
    var minimum: float = gun.reach_min()
    var previous: float = gun.reach_max()
    var was_full: bool = gun.rounds==gun.full_rounds()
    _swap(gun,variant)
    if gun.get_script()!=variant or gun.reach_min()!=minimum or gun.reach_max()!=MAX_RANGE:
        _swap(gun,base)
        api.log_warn("PzH: ursprüngliche Reichweite wiederhergestellt")
        return
    # Only enlarge a full stock load. Clients receive the actual count from the host.
    if was_full and not r.v.net_puppet:
        gun.rounds = gun.full_rounds()
    r.range_base = base
    r.range_launcher = gun
    r.direct_limit = previous
    api.log_info("PzH Reichweite %s %.0f–%.0f (vorher %.0f)" % [r.v.name,minimum,gun.reach_max(),previous])

func restore(r: Dictionary):
    if not r.has("range_base"):
        return
    var gun = r.range_launcher
    if is_instance_valid(gun) and gun.get_script()==variants.get(r.range_base):
        _swap(gun,r.range_base)
        gun.rounds = mini(gun.rounds,gun.full_rounds())
        gun.owed = mini(gun.owed,gun.rounds)

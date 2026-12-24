extends RefCounted

const MAX_RANGE := 300.0
var variants := {}

# CTD's ResearchFuze uses MAX_REACH in reach_max, _flat_range and
# _firing_point. Build a private variant so all three checks agree and the
# installed CTD scripts, airburst research and other howitzers stay intact.
func _ctd_variant(base: Script, owner_script: GDScript):
    if owner_script.get_script_constant_map().get("ResearchFuze") != base:
        return null
    var code := owner_script.source_code
    var marker := "const MAX_REACH := 420.0"
    if code.count(marker)!=1 or base.get_script_constant_map().get("MAX_REACH")!=420.0:
        return null
    var copy := GDScript.new()
    copy.source_code = code.replace(marker,"const MAX_REACH := %.1f" % MAX_RANGE)
    if copy.reload()!=OK:
        return null
    var variant = copy.get_script_constant_map().get("ResearchFuze")
    if not variant or variant.get_base_script()!=base.get_base_script():
        return null
    return variant

func _variant(api,base: Script):
    if Engine.has_meta(&"call_to_defilade"):
        var ctd = Engine.get_meta(&"call_to_defilade")
        var d30 = ctd.get("d30") if is_instance_valid(ctd) else null
        if is_instance_valid(d30) and d30.get_script() is GDScript:
            var parent: GDScript = d30.get_script()
            if parent.get_script_constant_map().get("ResearchFuze")==base:
                return _ctd_variant(base,parent)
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

extends RefCounted

func _swap(vehicle, replacement):
    var saved := {}
    var base = vehicle.get_script()
    if base == Patria: base = base.get_base_script()
    for prop in base.get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            saved[prop.name] = vehicle.get(prop.name)
    vehicle.set_script(replacement)
    for field in saved:
        if not is_same(vehicle.get(field), saved[field]):
            vehicle.set(field, saved[field])

func attach(vehicle, play_shot: Callable):
    if vehicle.get_script() != Vehicle or vehicle.kind != Vehicle.Kind.STRYKER: return false
    if not is_instance_valid(vehicle.apc_gun) or not is_instance_valid(vehicle._mg_cls): return false
    var fraction = vehicle.hp / vehicle.max_hp()
    _swap(vehicle, Patria)
    if vehicle.get_script() != Patria: return false
    # Network replicas already receive absolute HP from the host.
    if not vehicle.net_puppet:
        vehicle.hp = fraction * vehicle.max_hp()
    vehicle.bw_play_shot = play_shot
    vehicle.fit_patria()
    return true

func detach(vehicle):
    if vehicle.get_script() == Patria:
        var fraction = vehicle.hp / vehicle.max_hp()
        vehicle.restore_patria()
        _swap(vehicle, Vehicle)
        if not vehicle.net_puppet:
            vehicle.hp = fraction * vehicle.max_hp()

# Share one vehicle subclass with the existing .50 sound hook.
class Patria extends Vehicle:
    const REACH := 100.0
    const DAMAGE := 45.0
    const INTERVAL := 60.0 / 600.0
    const SPREAD := 0.85
    var bw_play_shot: Callable
    var stock_spec: Dictionary
    var stock_kit: SoldierClass
    var stock_interval: float
    var stock_reach: float

    func max_hp() -> float:
        return 375.0

    func top_speed() -> float:
        return 6.3

    func fit_patria():
        # Direct control reads the APC spec, autonomous fire also uses cached
        # hull fields and a SoldierClass. Keep all three local to this vehicle.
        stock_spec = apc_gun.spec
        stock_kit = _mg_cls
        stock_interval = _mg_iv
        stock_reach = _mg_reach
        apc_gun.spec = stock_spec.duplicate()
        apc_gun.spec.merge({"damage":DAMAGE, "interval":INTERVAL, "spread":SPREAD, "reach":REACH}, true)
        _mg_iv = INTERVAL
        _mg_reach = REACH
        _mg_cls = SoldierClass.new()
        for prop in stock_kit.get_script().get_script_property_list():
            if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
                _mg_cls.set(prop.name, stock_kit.get(prop.name))
        _mg_cls.damage = DAMAGE
        _mg_cls.fire_interval = INTERVAL
        _mg_cls.sight_range = REACH
        _mg_cls.spread = SPREAD

    func restore_patria():
        if is_instance_valid(apc_gun):
            apc_gun.spec = stock_spec
        _mg_cls = stock_kit
        _mg_iv = stock_interval
        _mg_reach = stock_reach

    func _shoot_mg_at(origin: Vector3, at: Vector3, smoke_every: int, reach: float = Soldier.MUZZLE_RANGE, sound: int = -1, sound_db: float = 0.0) -> bool:
        if not bw_play_shot.is_valid():
            return super._shoot_mg_at(origin, at, smoke_every, reach, sound, sound_db)
        if bw_play_shot.call(sound_db):
            sound_db = -80.0
        return super._shoot_mg_at(origin, at, smoke_every, reach, Game.Sfx.HULL_HMG, sound_db)

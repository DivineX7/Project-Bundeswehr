extends RefCounted

func _swap(vehicle, replacement):
    var saved := {}
    for prop in vehicle.get_script().get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            saved[prop.name] = vehicle.get(prop.name)
    vehicle.set_script(replacement)
    for field in saved:
        if not is_same(vehicle.get(field), saved[field]):
            vehicle.set(field, saved[field])

func attach(vehicle):
    if vehicle.get_script() != Vehicle: return false
    _swap(vehicle, Patria)
    return vehicle.get_script() == Patria

func detach(vehicle):
    if vehicle.get_script() == Patria:
        _swap(vehicle, Vehicle)

class Patria extends Vehicle:
    func _shoot_mg_at(origin: Vector3, at: Vector3, smoke_every: int, reach: float = Soldier.MUZZLE_RANGE, sound: int = -1, sound_db: float = 0.0) -> bool:
        if not has_meta(&"_bw_patria_hmg"):
            return super._shoot_mg_at(origin, at, smoke_every, reach, sound, sound_db)
        var callback: Callable = get_meta(&"_bw_patria_hmg")
        if callback.is_valid() and callback.call(sound_db):
            sound_db = -80.0
        return super._shoot_mg_at(origin, at, smoke_every, reach, Game.Sfx.HULL_HMG, sound_db)

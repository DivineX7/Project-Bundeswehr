extends "res://scripts/fx/vehicle_sound.gd"

# The same mixer continues serving every other hull, including Marder.
# Reuse its live audio banks. Do not initialize a second set of voices.
func _init(_owner: Audio):
    pass

func _tick_hull(h:RefCounted,dt:float,now:float) -> void:
    if is_instance_valid(h.v) and h.v.get_meta(&"bw_unit_id","")=="bw_puma_s1":
        h.near_w=0.
        h.far_w=0.
        h.level=0.
        h.engine_on=false
        return
    super._tick_hull(h,dt,now)

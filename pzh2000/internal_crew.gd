extends "res://scripts/units/howitzer_crew.gd"

# Keep the launcher's readiness and trigger interface without creating infantry.
var _internal_active := false
var _remaining := 0.0
var _seen_shots := 0
var _trigger_wait := false
var pull_count := 0
var pull_checks := 0
var firing_state = null
var on_target := false

func pending_shot() -> bool:
    if firing_state==null or launcher.state!=firing_state or launcher.owed<=0:
        return false
    if not launcher.target.is_finite() or launcher._reload_left>0.0 or launcher.masked_now or not _have_men():
        return false
    var bore: Vector3 = (launcher.rig._muzzle.global_position-launcher.rig._breech.global_position).normalized()
    var desired: Vector3 = (launcher.target-launcher.rig._breech.global_position).slide(Vector3.UP).normalized()
    return bore.slide(Vector3.UP).normalized().dot(desired)>0.999 and absf(asin(clampf(bore.y,-1.0,1.0))-launcher._want_heavy_elev)<0.02

func _init(l,r):
    super(l,r)
    _seen_shots = l.fired
    _remaining = maxf(0.0,l._reload_left)

func deploy(bearing) -> void:
    _internal_active = true
    ph = 10
    relay(bearing)

func relay(bearing) -> void:
    lay_yaw = bearing
    _laid_yaw = bearing

func pack() -> void:
    on_target = false
    _internal_active = false
    ph = 0
    want_fire = false
    _pulled = false
    loaded = false
    _trigger_wait = false

func deployed() -> bool:
    return _internal_active

func packed() -> bool:
    return not _internal_active

func progress() -> float:
    return 1.0 if _internal_active else 0.0

func ready_to_fire() -> bool:
    return _internal_active and loaded and not _trigger_wait and launcher.rounds > 0

func take_pull() -> bool:
    pull_checks += 1
    if not on_target or not ready_to_fire() or not (want_fire or pending_shot()):
        return false
    _pulled = false
    _trigger_wait = true
    pull_count += 1
    return true

func tick(delta) -> void:
    if launcher.fired != _seen_shots:
        _seen_shots = launcher.fired
        _remaining = maxf(launcher._reload_left,launcher.round_gap())
    _trigger_wait = false
    _remaining = maxf(0.0,_remaining-delta)
    # The M119 holds its timer at 0.50 until the loader reports a chambered round.
    # Only the internal countdown controls that acknowledgement.
    loaded = _internal_active and _remaining<=0.0 and launcher.rounds>0
    if _internal_active:
        _lay_now()
        _laid_yaw = lay_yaw
        _laid_elev = lay_elev
        cranked = true
        _pulled = on_target and loaded and (want_fire or pending_shot())

func _make_men() -> void:
    pass

func _have_men() -> bool:
    return not veh.dead and not veh.has_meta("ctd_abandoned")

func lost() -> bool:
    return not _have_men()

func door_open(_side) -> float:
    return 0.0

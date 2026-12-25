extends GradLauncher

const POD := 6
const CAPACITY := 2 * POD
const INTERVAL := 2.0
const POD_GAP := 25.0
const MAX_REACH := 400.0
const AIM_ERROR_FACTOR := 0.75
const SPREAD_FACTOR := 0.5

func _rack_rounds() -> int:
    return CAPACITY

func full_rounds() -> int:
    return CAPACITY

func _rack_max_range() -> float:
    return MAX_REACH

func reach_max() -> float:
    return _rack_max_range()

func _rack_cadence() -> float:
    return INTERVAL

func round_gap() -> float:
    return INTERVAL

func _rack_aim_error() -> float:
    return super._rack_aim_error() * AIM_ERROR_FACTOR

func _rack_spread_error() -> float:
    return super._rack_spread_error() * SPREAD_FACTOR

func _tick_firing(delta: float) -> void:
    if veh.net_puppet:return
    var before := rounds
    super._tick_firing(delta)
    # A full mission fires at 0..10 and 35..45. Do not start a new order
    # or insert a wait after the last rocket of a short mission.
    if before == POD + 1 and rounds == POD and owed > 0:
        _shot_t = POD_GAP

# Empty launchers normally start a supply run at the end of a salvo.
# Also cover idle launchers after a cancelled order or unavailable supply.
var _retry := 0.0
var _pending := 0
var _split_delivery := false
var _return_after_load := false

func _tick_idle(delta: float) -> void:
    if veh.net_puppet or veh.dead:return
    # A new order can interrupt loading. Never carry a deferred return
    # order or unmounted pod over into a later supply transaction.
    _pending = 0
    _return_after_load = false
    super._tick_idle(delta)
    if state != State.IDLE or rounds > 0 or owed > 0:
        return
    _retry -= delta
    if _retry > 0.0 or veh.has_orders() or _topping:
        return
    _retry = REARM_REPLAN
    if reserve_rounds > 0 or _depot_point().is_finite():
        _begin_rearm()

# Keep a single native supply transaction. The first six become available
# halfway through loading. Hold the rest of the paid delivery on the rack
# until the second pod is ready, then resume the native return order.
func _head_back() -> bool:
    if _split_delivery and rounds > POD:
        _return_after_load = true
        return true
    return super._head_back()

func _tick_rearm_load(delta: float) -> void:
    if veh.net_puppet or veh.dead:return
    if _pending > 0:
        _rearm_t = maxf(0.0, _rearm_t - delta)
        if _rearm_t > 0.0:return
        rounds = mini(CAPACITY,rounds + _pending)
        _pending = 0
        state = State.IDLE
        if _return_after_load:
            _return_after_load = false
            _head_back()
        return
    var pod_time := _rack_rearm_time() * 0.5
    var remaining := minf(pod_time, maxf(0.0, _rearm_t - delta))
    _split_delivery = rounds == 0 and remaining > 0.0 and _rearm_t <= pod_time + delta
    super._tick_rearm_load(delta + remaining if _split_delivery else delta)
    if _split_delivery and rounds > POD:
        _pending = rounds - POD
        rounds = POD
        state = State.REARM_LOAD
        _rearm_t = remaining
    _split_delivery = false

func sandbox_fill() -> void:
    _pending = 0
    _return_after_load = false
    super.sandbox_fill()

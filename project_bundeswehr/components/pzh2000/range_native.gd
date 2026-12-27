extends HowitzerLauncher

const CALIBRE_MM := 155

# Defilade's 'calibre' is a blast multiplier, not a millimetre measurement.
# PzhShell scales damage, radii and FX independently at impact.
func configure_shell(shell: HeavyArtilleryShell) -> void:
    shell.set_meta(&"bw_calibre_mm",CALIBRE_MM)
    shell.calibre = M119_CALIBRE
    shell.howitzer = true

func _steer_round(shell: HeavyArtilleryShell) -> void:
    super._steer_round(shell)
    configure_shell(shell)

func full_rounds() -> int:
    return 60

func round_gap() -> float:
    return 6.0

func _fire_heavy() -> bool:
    if not super._fire_heavy():
        return false
    # Native fire writes 11 s before the loader ticks and before the next MP snapshot.
    _reload_left = round_gap()
    return true

func reach_max() -> float:
    return 450.0

# Native order checks also compare the measured distance to a static limit.
# Only adapt that check, leaving the actual target and shot coordinates alone.
func _flat_range(to: Vector3) -> float:
    var distance := super._flat_range(to)
    var native_limit := heavy_max_range()
    if distance > reach_max():
        return native_limit + (distance-reach_max())
    return minf(distance,native_limit)

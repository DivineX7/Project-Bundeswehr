extends HowitzerLauncher

func reach_max() -> float:
    return 650.0

# Native order checks also compare the measured distance to a static limit.
# Only adapt that check, leaving the actual target and shot coordinates alone.
func _flat_range(to: Vector3) -> float:
    var distance := super._flat_range(to)
    var native_limit := heavy_max_range()
    if distance > reach_max():
        return native_limit + (distance-reach_max())
    return minf(distance,native_limit)

extends GradLauncher

const CAPACITY := 12
const MIN_REACH := 100.0
const MAX_REACH := 850.0

func _rack_rounds() -> int:
    return CAPACITY

func full_rounds() -> int:
    return CAPACITY

func _rack_min_range() -> float:
    return MIN_REACH

func _rack_max_range() -> float:
    return MAX_REACH

func reach_min() -> float:
    return MIN_REACH

func reach_max() -> float:
    return MAX_REACH

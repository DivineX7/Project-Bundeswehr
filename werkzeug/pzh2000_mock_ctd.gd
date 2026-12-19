extends RefCounted
class ResearchFuze extends "res://pzh2000_mock_gun.gd".Gun:
    const MAX_REACH := 420.0
    func reach_max() -> float: return MAX_REACH
    func _flat_range(to:Vector3) -> float:
        var d=super._flat_range(to)
        if d>MAX_REACH:
            return heavy_max_range()+(d-MAX_REACH)
        return minf(d,heavy_max_range())

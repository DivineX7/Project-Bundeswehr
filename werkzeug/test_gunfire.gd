extends RefCounted

var stock_calls := 0

func _init(_owner): pass

func shot(_from, _at: Vector3, _kind: int, _db: float) -> bool:
    stock_calls += 1
    return false

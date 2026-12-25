extends "res://scripts/fx/gunfire.gd"

var bw_callback: Callable

# State comes from the live mixer. Do not start a second bank load.
func _init(_owner: Audio):
    pass

# Game.on_sound uses the return value to decide whether to play its fallback.
func shot(from: Soldier, at: Vector3, kind: int, db: float) -> bool:
    if kind == Game.Sfx.SHOT and from != null and bw_callback.is_valid() and bw_callback.call(from, at):
        return true
    return super.shot(from, at, kind, db)

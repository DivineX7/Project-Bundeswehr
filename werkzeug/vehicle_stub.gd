extends Node3D
enum Kind {APC=1, BRADLEY=9}
var kind := 1
var dead := false
var bay = self
var passengers := 0
var dismounting := false
class Utility extends RefCounted:
    var wounded := []
    var prisoners := []
    var bearer
    var coming := []
var utility := Utility.new()
var crates := 7
func aboard(): return passengers
func has_duel_weapon() -> bool: return false
func weapon_range() -> float: return 0.0
func gun_range() -> float: return 105.0

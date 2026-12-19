extends RefCounted
var launcher
var veh
var men = [null,null]
var ph=0
var t=0.0
var loaded=false
var holding=false
var want_fire=false
var _pulled=false
var lay_yaw=0.0
var lay_elev=0.0
var _laid_yaw=0.0
var _laid_elev=0.0
var cranked=false
func _lay_now(): cranked=true
func _init(l,r):
    launcher=l
    veh=l.get_parent()
func deploy(bearing:float)->void:
    lay_yaw=bearing
    ph=10
    _make_men()
func _make_men()->void: men=[RefCounted.new(),RefCounted.new()]
func _put_away_men(): men=[null,null]
func packed()->bool: return ph==0
func lost()->bool: return false
func tick(delta:float)->void: pass
func door_open(side:int)->float: return 0.0

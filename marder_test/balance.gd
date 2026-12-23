extends RefCounted

# Loaded only inside Defilade. Never replace another mod's vehicle script.
var price_base := -1.0
var price_set := -1.0

func effects_bus() -> StringName:
    return MenuMusic.sfx_bus()

func figure_cache():
    return UnitFigures._tex

func prepare_figure():
    UnitFigures.texture(Faction.Kind.BLUE, &"bradley", Vehicle.Kind.BRADLEY)

func figure_key():
    return "%d|bradley|%d" % [Faction.Kind.BLUE,Vehicle.Kind.BRADLEY]

func west_sidebar(cmd) -> bool:
    return cmd.team >= 0 and Game.faction_of(cmd.team) == Faction.Kind.BLUE

func tool_id() -> int:
    return CommandLayer.Tool.BRADLEY

func pricing(enabled: bool):
    var t := CommandLayer.Tool.BRADLEY
    var settings = RtsSettings.i()
    if settings == null or settings.tool_cost.size() <= t:
        return
    if enabled and price_base < 0:
        price_base = settings.tool_cost[t]
        price_set = price_base
    if enabled and settings.tool_cost[t] == price_set:
        price_set = roundf(price_base * 0.85)
        settings.tool_cost[t] = price_set
    elif not enabled and price_base >= 0:
        if settings.tool_cost[t] == price_set:
            settings.tool_cost[t] = price_base
        price_base = -1.0

# The save graph otherwise records external subclasses as a CharacterBody3D
# with no vehicle fields. Let the native vehicle maker rebuild the hull and
# crew. The normal mod scan restores the variant from its saved metadata.
var save_type

func register_save_type(script):
    if not ResourceLoader.exists("res://scripts/core/save_graph.gd"):
        return
    var graph = load("res://scripts/core/save_graph.gd")
    if not graph or not graph.get("_inner_keys") is Dictionary:
        return
    if graph.key_of(script) != "":
        return
    var keys = graph.get("_inner_keys")
    if keys is Dictionary and not keys.has(script):
        keys[script] = graph.key_of(Vehicle)
        save_type = script

func unregister_save_type():
    if save_type:
        var graph = load("res://scripts/core/save_graph.gd")
        var keys = graph.get("_inner_keys")
        if keys is Dictionary and keys.get(save_type) == graph.key_of(Vehicle):
            keys.erase(save_type)
        save_type = null

func swap(obj, base, replacement):
    var saved := {}
    for prop in base.get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            saved[prop.name] = obj.get(prop.name)
    obj.set_script(replacement)
    for field in saved:
        if not is_same(obj.get(field),saved[field]):
            obj.set(field,saved[field])

func attach(r):
    var v = r.source
    if v.get_script() != Vehicle:
        return false
    swap(v,Vehicle,Marder)
    r.tuned = true
    v.bw_mg = Marker3D.new()
    v.bw_mg.name = "MG3"
    r.gun.add_child(v.bw_mg)
    v.bw_mg.position = Vector3(-0.80,-0.032,-0.24)
    v.bw_kit = Vehicle.mg_class(false)
    v.bw_belt = v.get_meta(&"bw_belt",Vehicle.COAX_BELT)
    v.bw_spare = v.get_meta(&"bw_spare",Vehicle.COAX_BELT*4)
    v.bw_rest = v.get_meta(&"bw_rest",0.0)
    tune_store(r)
    return true

func tune_store(r):
    var a = r.source.hull_ammo
    if a == null:
        return
    if r.has("supply") and r.supply[0] == a:
        # A depot replenishes the vehicle's main stores. Top up the MG reserve
        # on the same event, without giving extra belts on ordinary reloads.
        if a.stow > r.reserve_before or a.tows > r.missiles_before:
            r.source.bw_spare = Vehicle.COAX_BELT*4
    else:
        r.supply = [a,a.stow_max,a.tows_max]
    var belt: int = a.belt_size(r.source.kind)
    resize_store(r.source,a,maxi(0,420-belt),3)
    r.reserve_before = a.stow
    r.missiles_before = a.tows

# Preserve spending even across temporary capacity reductions.
func resize_store(v,a,capacity:int,missiles:int):
    var spent: int = a.stow_max-a.stow
    var fired: int = a.tows_max-a.tows
    if is_instance_valid(v):
        if a.stow == 0:
            spent += int(v.get_meta(&"bw_reserve_gap",0))
        if a.tows == 0:
            fired += int(v.get_meta(&"bw_missile_gap",0))
        v.set_meta(&"bw_reserve_gap",maxi(0,spent-capacity))
        v.set_meta(&"bw_missile_gap",maxi(0,fired-missiles))
    a.stow = clampi(capacity-spent,0,capacity)
    a.stow_max = capacity
    a.tows = clampi(missiles-fired,0,missiles)
    a.tows_max = missiles

func detach(r):
    if not r.get("tuned",false):
        return
    var v = r.source
    if r.has("supply"):
        var a = r.supply[0]
        if is_instance_valid(a):
            resize_store(v,a,r.supply[1],r.supply[2])
    if is_instance_valid(v) and v.get_script() == Marder:
        v.set_meta(&"bw_belt",v.bw_belt)
        v.set_meta(&"bw_spare",v.bw_spare)
        v.set_meta(&"bw_rest",v.bw_rest)
        swap(v,Vehicle,Vehicle)

func fit_round(c):
    if c.get_script() == CannonShell:
        swap(c,CannonShell,Round20)
        c.armour *= 0.7
        c.harm_k *= 0.85
    elif c.get_script() == Rocket and c.tow:
        swap(c,Rocket,Milan)
        c.armour *= 0.85

class Round20 extends CannonShell:
    func _burst(at: Vector3, normal: Vector3, body: Object = null) -> void:
        if body is Vehicle and (body.is_tank() or body.is_ifv()) and randf() >= 0.65:
            armour *= Vehicle.RICOCHET_BLEED
        super._burst(at,normal,body)

class Milan extends Rocket:
    func _burst(at: Vector3, normal: Vector3, body: Object = null) -> void:
        if body is Vehicle and (body.is_tank() or body.is_ifv()) and randf() >= 0.80:
            armour *= Vehicle.RICOCHET_BLEED
        super._burst(at,normal,body)

class Marder extends Vehicle:
    var bw_mg: Marker3D
    var bw_kit
    var bw_belt := 0
    var bw_spare := 0
    var bw_rest := 0.0
    var bw_burst := 0
    var bw_shots := 0
    var bw_sound: Callable
    var bw_flash: MeshInstance3D
    var bw_light := 0.0
    var bw_new_flash := false
    var bw_shared_target := 0

    func weapon_range() -> float:
        return Vehicle.ifv_gun_reach()*0.9

    func label() -> String:
        return "Marder 1A3"

    func hull_reach() -> float:
        return weapon_range()

    func _ifv_hull_ok(v, sight: Vector3, reach: float, minimum: float) -> bool:
        var limit := Vehicle.tow_reach()*0.75 if _tow_ready() else weapon_range()
        return super._ifv_hull_ok(v,sight,minf(limit,reach),minimum)

    func _ifv_pick_hull(sight: Vector3, reach: float, minimum: float) -> Vehicle:
        var limit := Vehicle.tow_reach()*0.75 if _tow_ready() else weapon_range()
        return super._ifv_pick_hull(sight,minf(limit,reach),minimum)

    func _mg_man_in_envelope(who: Soldier) -> bool:
        return super._mg_man_in_envelope(who) and global_position.distance_to(who.global_position) <= weapon_range()

    func _ifv_fire(at: Vector3) -> void:
        if global_position.distance_to(at) > weapon_range()+0.1:
            _mg_left = 0
            return
        var target_id := _mg_target.get_instance_id() if is_instance_valid(_mg_target) else 0
        var prior := _mg_rounds
        super._ifv_fire(at)
        if prior != _mg_rounds:
            if bw_sound.is_valid():
                bw_sound.call("20mm")
            _mg_cd /= 1.25
            bw_shared_target = target_id if not is_instance_valid(_ifv_hull) else 0

    func _fire_tow(at: Vector3) -> void:
        if global_position.distance_to(at) > Vehicle.tow_reach()*0.75+0.1:
            return
        var prior := tows_fired
        super._fire_tow(at)
        if prior != tows_fired:
            _tow_t *= 1.25

    func _ifv_tick(delta: float) -> void:
        bw_rest = maxf(0,bw_rest-delta)
        if bw_belt == 0 and bw_rest <= 0 and bw_spare > 0:
            bw_belt = mini(COAX_BELT,bw_spare)
            bw_spare -= bw_belt
        # Let the original gun select and track the only allowed target.
        super._ifv_tick(delta)
        if dead or not is_instance_valid(_mg_target) or is_instance_valid(_ifv_hull) or _mg_target.dead or _mg_target.downed or _mg_target.team == team:
            bw_burst = 0
            bw_shared_target = 0
            return
        # On a new target, wait for the cannon's first shot. The MG can
        # still cover a reload or fire when cannon ammunition is exhausted.
        if bw_shared_target != _mg_target.get_instance_id():
            bw_shared_target = 0
            bw_burst = 0
            if _mg_belt > 0 and _mg_reload <= 0.0:
                return
        if not is_instance_valid(bw_mg) or not is_instance_valid(_mg) or bw_rest > 0 or bw_belt <= 0:
            return
        var aim := _mg_target.chest_position()
        # Both weapons use the turret axis. Checking from the offset MG barrel
        # would incorrectly reject nearby targets even with the gun aligned.
        var diff := aim - _mg.global_position
        var aligned := absf(angle_difference(_mg_yaw,atan2(-diff.x,-diff.z)-global_rotation.y)) <= COAX_LAY
        if aligned and _can_see(bw_mg.global_position,_mg_target):
            bw_fire(aim)

    func bw_visual(delta: float):
        if not bw_new_flash:
            bw_light = maxf(0,bw_light-delta)
        bw_new_flash = false
        if is_instance_valid(bw_flash):
            bw_flash.visible = bw_light > 0

    func bw_fire(aim: Vector3) -> bool:
        if bw_rest > 0 or bw_belt <= 0 or not is_instance_valid(bw_mg) or not is_instance_valid(bw_kit):
            return false
        var origin := bw_mg.global_position
        var dist := origin.distance_to(aim)
        if dist < COAX_MIN_RANGE or dist > COAX_RANGE or not _sees_point(origin,aim):
            return false
        var prev = _mg_cls
        var fx = get_tree().current_scene.get_node_or_null("FX/MuzzleBlasts_rifle") if get_tree().current_scene else null
        var start: int = fx._lane_cursor[0] if is_instance_valid(fx) and fx.get("_lane_cursor") is PackedInt32Array and fx._lane_cursor.size()==1 else -1
        var original_tip = _mg_muzzle
        _mg_muzzle = bw_mg
        _mg_cls = bw_kit
        var fired = _shoot_mg_at(origin,aim,MG_SMOKE_EVERY,COAX_RANGE)
        _mg_cls = prev
        _mg_muzzle = original_tip
        if not fired:
            return false
        if bw_sound.is_valid():
            bw_sound.call("MG3")
        if start >= 0 and fx._lane_cursor[0] != start and is_instance_valid(fx._batch):
            var mm: MultiMesh = fx._batch.multimesh
            if mm and start < mm.instance_count:
                var t := mm.get_instance_transform(start)
                if t.origin.distance_to(fx._batch.to_local(origin)) < 0.1:
                    t.basis = t.basis.scaled(Vector3.ONE*0.2)
                    t.origin = fx._batch.to_local(bw_mg.to_global(Vector3(0,0,-0.43)))
                    mm.set_instance_transform(start,t)
        bw_light = 0.055
        bw_new_flash = true
        if is_instance_valid(bw_flash):
            bw_flash.visible = true
        bw_belt -= 1
        bw_shots += 1
        if bw_burst <= 0:
            bw_burst = randi_range(8,16)
        bw_burst -= 1
        bw_rest = COAX_INTERVAL if bw_burst > 0 else randf_range(0.7,1.6)
        if bw_belt == 0:
            bw_rest = COAX_RELOAD
        return true

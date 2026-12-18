extends Node

var _api
var _template: Node3D
var _rigs: Dictionary = {}
var _kind_by_script: Dictionary = {}
var _wanted := false
var _cooldown := 0.0
var _reported := false
var _battle: Node
var _balance
var _display
var _ui_timer := 0.0

func _mod_init(api) -> void:
    _api = api
    if api.has_method("load_script"):
        var logic = api.load_script("balance.gd")
        if logic:
            _balance = logic.new()
        var ui = api.load_script("display.gd")
        if ui:
            _display = ui.new()
            _display.setup(api.mod_dir,_balance.tool_id() if _balance else 36)
    # SE queues the old instance for deletion during a same-frame reload.
    if name.begins_with("@"):
        get_tree().process_frame.connect(_restore_name, CONNECT_ONE_SHOT)
    api.register_setting("preview", {
        "type": "bool", "default": true,
        "label": "Marder 1A3 aktivieren",
        "description": "Ersetzt den Bradley im Einzelspieler. Deaktivieren stellt den Bradley wieder her.",
        "callback": _toggle
    })
    if _balance:
        _balance.register_options(api)
    _toggle(bool(api.get_setting("preview", true)))

func _restore_name() -> void:
    if get_parent() and not get_parent().has_node("Mod_bundeswehr_marder_test"):
        name = "Mod_bundeswehr_marder_test"

func _toggle(value: bool) -> void:
    _wanted = value
    _cooldown = 0.0
    _reported = false
    if not value:
        _restore_all()
        _kind_by_script.clear()
    set_process(value)

func _mod_unload() -> void:
    _toggle(false)
    if is_instance_valid(_template):
        _template.free()
    _template = null
    _balance = null
    _display = null
    _api = null

func _exit_tree() -> void:
    _mod_unload()

func _bradley(v: Node3D) -> bool:
    # Call to Defilade can add a derived vehicle script. Resolve the actual enum
    # on its base instead of assuming a numeric ID that may change after a patch.
    var vehicle_script := v.get_script() as Script
    if vehicle_script == null:
        return false
    if _kind_by_script.has(vehicle_script):
        return _kind_by_script[vehicle_script] != null and v.get("kind") == _kind_by_script[vehicle_script]
    var script := vehicle_script
    while script != null:
        var kind = script.get_script_constant_map().get("Kind")
        if kind is Dictionary and kind.has("BRADLEY"):
            _kind_by_script[vehicle_script] = kind["BRADLEY"]
            return v.get("kind") == kind["BRADLEY"]
        script = script.get_base_script()
    _kind_by_script[vehicle_script] = null
    return false

func _report(note: String) -> void:
    if not _reported:
        _api.log_warn(note)
        _reported = true

func _fit(v: Node3D) -> void:
    var base := v.get_node_or_null("Model") as Node3D
    var sprung := v.get_node_or_null("Model/Sprung") as Node3D
    # Defilade 0.1.249 M2A3 has Hull/Gear/Turret directly under Model.
    if not sprung and base and base.has_node("Turret"):
        sprung = base
    var yaw := v.get("_mg") as Node3D
    var barrel := v.get("_mg_barrel") as Node3D
    if sprung != null and not is_instance_valid(yaw):
        yaw = sprung.get_node_or_null("Turret") as Node3D
    if is_instance_valid(yaw) and not is_instance_valid(barrel):
        barrel = yaw.get_node_or_null("Gun") as Node3D
        # A combined turret mesh has no separate pitch pivot.
        if not barrel and yaw.has_node("Muzzle"):
            barrel = yaw
    if not base or not sprung or not is_instance_valid(yaw) or not is_instance_valid(barrel):
        _report("Bradley ohne passende Turmstruktur. Originalmodell bleibt sichtbar.")
        return
    if not _template:
        _template = _api.load_gltf("Marder.glb") as Node3D
        if not _template:
            _report("Marder.glb konnte nicht geladen werden.")
            _toggle(false)
            return
    var art := _template.duplicate() as Node3D
    var hull := art.find_child("Hull",true,false) as MeshInstance3D
    if not hull or not hull.has_node("Turret/Gun/Muzzle") or not hull.has_node("Turret/MILAN/MILAN_Exit"):
        art.free()
        _report("Unvollständiges Marder-Modell. Bradley bleibt sichtbar.")
        _toggle(false)
        return
    var old := {}
    for stock in base.find_children("*","MeshInstance3D",true,false):
        if stock.layers != 0:
            old[stock] = stock.layers
    if old.is_empty():
        art.free()
        return
    # M2A3's roof strip is a sibling of Model. Match its local bounds only,
    # leaving selection indicators and other independent attachments intact.
    for child in v.get_children():
        if child is MeshInstance3D and child.mesh and child.layers != 0:
            var box: AABB = child.transform * child.get_aabb()
            if box.size.is_equal_approx(Vector3(0.92, 0.03, 0.30)) and box.get_center().distance_to(Vector3(0, 2.27, 2.18)) < 0.05:
                old[child] = child.layers
    art.name = "BundeswehrMarder"
    sprung.add_child(art)
    for stock in old:
        stock.layers = 0
    _rigs[v.get_instance_id()] = {
        "source":v, "art":art, "old":old, "yaw":yaw, "barrel":barrel,
        "turret":hull.get_node("Turret"), "gun":hull.get_node("Turret/Gun"),
        "milan":hull.get_node("Turret/MILAN"),
        "tip":hull.get_node("Turret/Gun/Muzzle"),
        "muzzle":v.get("_mg_muzzle") as Node3D,
        "fx":null, "cursor":0, "rounds":0, "flash_time":0.0
    }
    var r: Dictionary = _rigs[v.get_instance_id()]
    _setup_running_gear(r,hull)
    r.flash = _make_flash(r.tip)
    if not is_instance_valid(r.muzzle):
        r.muzzle = yaw.get_node_or_null("Muzzle") as Node3D
    if is_instance_valid(r.muzzle):
        r.original = r.muzzle.position
    if _api.has_method("get_game"):
        var game = _api.get_game()
        var fx = game.get_node_or_null("FX/MuzzleBlasts_rifle") if is_instance_valid(game) else null
        if is_instance_valid(fx) and fx.get("_lane_cursor") is PackedInt32Array and fx._lane_cursor.size() == 1 and fx.get("_batch") is MultiMeshInstance3D and v.get("_mg_rounds") is int:
            r.fx = fx
            r.cursor = fx._lane_cursor[0]
            r.rounds = v._mg_rounds
    _api.log_info("Marder-Modell am Bradley aktiv.")
    if _balance and not _balance.attach(r):
        _report("Fremdes Fahrzeugskript erkannt. Nur Marder-Modell aktiv.")
    if r.get("tuned",false):
        v.bw_flash = _make_flash(v.bw_mg, 0.45)

func _setup_running_gear(r: Dictionary, hull: Node3D) -> void:
    r.last_pose = r.source.global_transform
    r.tracks = []
    for side in ["L","R"]:
        var belt := hull.get_node_or_null("Track"+side) as MeshInstance3D
        if not belt or not belt.mesh:
            continue
        # Materials are shared by all instances of the GLB until duplicated.
        var original := belt.get_active_material(0) as StandardMaterial3D
        if not original:
            continue
        var paint := original.duplicate() as StandardMaterial3D
        belt.set_surface_override_material(0,paint)
        var wheels := []
        for wheel in hull.find_children("Wheel"+side+"*", "MeshInstance3D",false,false):
            wheels.append([wheel, 2.0/maxf(0.1,wheel.get_aabb().size.y)])
        r.tracks.append({"paint":paint,"wheels":wheels,"offset":belt.get_aabb().get_center().x,"phase":0.0})
    r.door = hull.get_node_or_null("Ramp")
    r.native_door = r.source.get_node_or_null("Model/Ramp")
    r.door_rest = r.native_door.basis if is_instance_valid(r.native_door) else Basis.IDENTITY
    r.passengers = -1
    r.hold_open = 0.0
    r.open = 0.0

func _animate_hull(r: Dictionary, dt: float) -> void:
    var before: Transform3D = r.last_pose
    var now: Transform3D = r.source.global_transform
    r.last_pose = now
    var motion := now.origin - before.origin
    var travel := motion.dot(-(now.basis.z + before.basis.z).normalized())
    var turn := before.basis.z.signed_angle_to(now.basis.z, now.basis.y.normalized())
    if motion.length() < maxf(2.0,dt*40.0) and absf(turn)<1.2:
        for side in r.tracks:
            var step: float = travel + turn*side.offset
            if absf(step)<0.00001:
                continue
            # Measured 1.48 UV repeats per metre along the lower track run.
            side.phase = fposmod(side.phase + step*1.48,1.0)
            side.paint.uv1_offset = Vector3(0,side.phase,0)
            for entry in side.wheels:
                entry[0].rotate_x(-step*entry[1])
    if not is_instance_valid(r.door):
        return
    var moving := absf(travel)>maxf(0.01,dt*0.65)
    var bay = r.source.get("bay")
    var opening := false
    if is_instance_valid(bay):
        var passengers := int(bay.aboard()) if bay.has_method("aboard") else -1
        var boarding = bay.get("_moving")
        opening = bool(bay.get("dismounting")) or ((boarding is Array or boarding is Dictionary) and not boarding.is_empty())
        if passengers >= 0 and r.passengers >= 0 and passengers != r.passengers:
            r.hold_open = 1.35
        r.passengers = passengers
    if is_instance_valid(r.native_door):
        var rest: Basis = r.door_rest
        opening = opening or rest.orthonormalized().get_rotation_quaternion().angle_to(r.native_door.basis.orthonormalized().get_rotation_quaternion()) > 0.05
    if opening:
        r.hold_open = maxf(r.hold_open,0.55)
    if moving:
        r.hold_open = 0.0
    r.open = move_toward(r.open,1.0 if r.hold_open>0 else 0.0,dt/0.55)
    r.hold_open = maxf(0,r.hold_open-dt)
    r.door.rotation.x = 1.47*smoothstep(0,1,r.open)

func _make_flash(tip: Node3D, size_k := 1.0) -> MeshInstance3D:
    var flash := MeshInstance3D.new()
    var quad := QuadMesh.new()
    quad.size = Vector2(0.27, 0.62)*size_k
    var shader := Shader.new()
    var source := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
void vertex() {
    vec3 along = normalize(-MODEL_MATRIX[2].xyz);
    vec3 side = cross(along,INV_VIEW_MATRIX[2].xyz);
    if (length(side)<0.001) side=MODEL_MATRIX[0].xyz;
    vec3 world = MODEL_MATRIX[3].xyz + along*(1.0-UV.y)*0.62*size_factor + normalize(side)*VERTEX.x;
    POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(world,1.0);
}
void fragment() {
    float z=1.0-UV.y;
    float x=abs(UV.x*2.0-1.0);
    float w=0.25+0.7*sin(z*3.14159);
    float core=1.0-smoothstep(0.0,w,x);
    ALBEDO=mix(vec3(1.0,0.22,0.018), vec3(4.0,1.25,0.22),core*core);
    ALPHA=sqrt(core)*(1.0-smoothstep(0.12,1.0,z));
}
"""
    shader.code = source.replace("size_factor","%.3f" % size_k)
    var mat := ShaderMaterial.new()
    mat.shader = shader
    quad.material = mat
    flash.mesh = quad
    flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    flash.visible = false
    tip.add_child(flash)
    return flash

func _align_flash(r: Dictionary, delta: float) -> void:
    r.flash_time -= delta
    r.flash.visible = r.flash_time > 0.0
    var fx = r.fx
    if not is_instance_valid(fx) or not is_instance_valid(fx._batch) or fx._lane_cursor.is_empty():
        return
    var start: int = r.cursor
    r.cursor = fx._lane_cursor[0]
    var rounds: int = r.source._mg_rounds
    var fired: bool = rounds > r.rounds
    r.rounds = rounds
    if not fired or start == r.cursor:
        return
    var mm: MultiMesh = fx._batch.multimesh
    if mm == null or mm.instance_count == 0:
        return
    var at: Vector3 = fx._batch.to_local(r.tip.global_position)
    for k in posmod(r.cursor - start, mm.instance_count):
        var idx := (start + k) % mm.instance_count
        var t := mm.get_instance_transform(idx)
        if t.origin.distance_squared_to(at) > 0.0625:
            continue
        t.basis = t.basis.scaled(Vector3.ONE * 0.36)
        t.origin = fx._batch.to_local(r.tip.to_global(Vector3(0,0,-0.91)))
        mm.set_instance_transform(idx, t)
        r.flash_time = 0.085
        r.flash.visible = true
        break

func _restore(id: int) -> void:
    var r: Dictionary = _rigs[id]
    _rigs.erase(id)
    if _balance:
        _balance.detach(r)
    if is_instance_valid(r.muzzle) and r.has("original"):
        r.muzzle.position = r.original
    if is_instance_valid(r.art):
        r.art.visible = false
        r.art.queue_free()
    for mesh in r.old:
        if is_instance_valid(mesh) and mesh.layers == 0:
            mesh.layers = r.old[mesh]

func _restore_all() -> void:
    if _display:
        _display.restore()
    if _balance:
        _balance.pricing(false)
    if is_instance_valid(_battle) and _battle.child_entered_tree.is_connected(_on_spawn):
        _battle.child_entered_tree.disconnect(_on_spawn)
    _battle = null
    for id in _rigs.keys():
        _restore(id)

# The game assigns the owner and the TOW flag only after add_child returns.
func _on_spawn(node: Node) -> void:
    if _balance and node is Node3D and node.get("harm_k") is float and node.get("calibre") is float:
        _cannon_round.call_deferred(node)
    if not _rigs.is_empty() and node is Node3D and node.get("tow") is bool and node.get("_from") is Vector3:
        var pool = _battle.get("_puffs")
        var cursor = pool.get("cursor") if is_instance_valid(pool) else null
        _launch.call_deferred(node, pool, cursor)

func _cannon_round(shell):
    if not _balance or not _wanted or not is_instance_valid(shell) or not shell.is_inside_tree() or shell.get("net_cosmetic"):
        return
    var shooter = shell.get("shooter")
    if is_instance_valid(shooter) and _rigs.get(shooter.get_instance_id(),{}).get("tuned",false) and not _api.is_online_mp() and _api.is_in_match():
        _balance.fit_round(shell)

func _launch(rocket, pool, cursor) -> void:
    if not _wanted or not is_instance_valid(rocket) or not rocket.is_inside_tree() or not rocket.get("tow"):
        return
    if _api.is_online_mp() or not _api.is_in_match() or rocket.get("net_cosmetic"):
        return
    var owner_node = rocket.get("shooter")
    if not is_instance_valid(owner_node) or not _rigs.has(owner_node.get_instance_id()):
        return
    var r: Dictionary = _rigs[owner_node.get_instance_id()]
    if not is_instance_valid(r.milan) or not r.milan.is_inside_tree():
        return
    var marker := r.milan.get_node_or_null("MILAN_Exit") as Node3D
    if marker == null:
        return
    var origin: Vector3 = rocket.get("_from")
    var shift := marker.global_position - origin
    if shift.length_squared() > 16.0 or rocket.global_position.distance_squared_to(origin) > 4.0:
        return
    # Preserve in-frame travel, native guidance, ammunition and reload logic.
    rocket.set("_from", marker.global_position)
    rocket.global_position += shift
    _launch_smoke(pool, cursor, origin, shift)
    if _balance and r.get("tuned",false):
        _balance.fit_round(rocket)

func _launch_smoke(pool, cursor, origin: Vector3, shift: Vector3) -> void:
    if not is_instance_valid(pool) or not cursor is int or not pool.get("positions") is Array:
        return
    var n: int = pool.positions.size()
    if n < 8 or not pool.get("tint") is Array or pool.tint.size() < n or not pool.get("age") is Array or pool.age.size() < n:
        return
    # Only the contiguous launch plume, never the snow, tracer or gun effects.
    for k in mini(13, posmod(pool.cursor - cursor, n)):
        var i: int = (cursor + k) % n
        var c: Color = pool.tint[i]
        var rgb := Vector3(c.r,c.g,c.b)
        if rgb.distance_to(Vector3(0.55,0.53,0.50)) > 0.003 and rgb.distance_to(Vector3(0.56,0.545,0.52)) > 0.003:
            break
        if pool.age[i] > 0.1 or origin.distance_squared_to(pool.positions[i]) > 25.0:
            break
        pool.positions[i] += shift

func _scan() -> void:
    if _api.is_online_mp() or not _api.is_in_match():
        _restore_all()
        _kind_by_script.clear()
        return
    var matched := {}
    if _display:
        _display.bind_game(_api.get_game())
    if _balance:
        _balance.pricing(true)
    for v in _api.get_vehicles():
        if not is_instance_valid(v) or not v is Node3D or not v.is_inside_tree() or v.get("dead"):
            continue
        if not _bradley(v):
            continue
        var id: int = v.get_instance_id()
        matched[id] = true
        if _balance and _rigs.has(id) and _rigs[id].get("tuned",false):
            _balance.tune_store(_rigs[id])
        if not _rigs.has(id):
            _fit(v)
            if not _wanted:
                return
    for id in _rigs.keys():
        if not matched.has(id):
            _restore(id)
    if not _rigs.is_empty() and _api.has_method("get_game"):
        var current = _api.get_game()
        if is_instance_valid(current) and current != _battle:
            if is_instance_valid(_battle) and _battle.child_entered_tree.is_connected(_on_spawn):
                _battle.child_entered_tree.disconnect(_on_spawn)
            _battle = current
            _battle.child_entered_tree.connect(_on_spawn)

func _process(delta: float) -> void:
    if not _wanted or _api == null:
        return
    _cooldown -= delta
    if _cooldown <= 0.0:
        _cooldown = 0.5
        _scan()
    for id in _rigs.keys():
        var r: Dictionary = _rigs[id]
        if not is_instance_valid(r.source) or not is_instance_valid(r.art) or not is_instance_valid(r.yaw) or not is_instance_valid(r.barrel) or r.source.get("dead"):
            _restore(id)
            continue
        r.turret.rotation.y = r.yaw.rotation.y
        _animate_hull(r,delta)
        r.gun.rotation.x = r.barrel.rotation.x
        r.milan.rotation.x = clampf(r.barrel.rotation.x, deg_to_rad(-5.0), deg_to_rad(15.0))
        if is_instance_valid(r.muzzle):
            var delta_pos: Vector3 = r.tip.global_position - r.muzzle.global_position
            if delta_pos.length_squared() > 0.00000001:
                r.muzzle.global_position = r.tip.global_position
        _align_flash(r, delta)
        if r.get("tuned",false) and r.source.has_method("bw_visual"):
            r.source.bw_visual(delta)
    _ui_timer -= delta
    if _display and _ui_timer <= 0.0:
        _ui_timer = 0.10
        _display.refresh(_rigs)

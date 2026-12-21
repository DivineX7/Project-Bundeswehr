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

# Mono loops are shared. Each Marder has independent spatial playback.
var _drive_samples := []
var _drive_bus: StringName = &"Master"

func _load_drive_audio(api) -> void:
    if not api.has_method("load_audio"):
        return
    for file in ["Leerlauf.wav","Motor.wav","Ketten.wav"]:
        var wav := api.load_audio(file) as AudioStreamWAV
        if not wav or wav.get_length() <= 0.0:
            _drive_samples.clear()
            _report("Fahrgeräusch fehlt: "+file)
            return
        wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
        wav.loop_begin = 0
        wav.loop_end = roundi(wav.get_length()*wav.mix_rate)
        _drive_samples.append(wav)

func _attach_drive(r: Dictionary) -> void:
    if _drive_samples.size()!=3:
        return
    r.players = []
    r.speed = 0.0
    r.steering = 0.0
    r.motion_mix = 0.0
    for i in 3:
        var p := AudioStreamPlayer3D.new()
        p.name = ["BWIdle","BWDiesel","BWTracks"][i]
        p.stream = _drive_samples[i]
        p.bus = _drive_bus
        p.unit_size = 22.0
        p.max_distance = 185.0
        p.max_db = -4.0
        p.volume_db = -80.0
        p.position = Vector3(0,0.9,0)
        r.art.add_child(p)
        r.players.append(p)

func _voice(p: AudioStreamPlayer3D, gain: float, pitch: float, seed_id: int) -> void:
    if gain < 0.001:
        if p.playing:
            p.stop()
        return
    p.volume_db = linear_to_db(gain)
    p.pitch_scale = pitch
    if not p.playing:
        # Keep adjacent vehicles out of phase without consuming game RNG.
        p.play(fposmod(float(seed_id%7919)*0.61803399,1.0)*p.stream.get_length())

func _drive(r: Dictionary, travel: float, turn: float, dt: float) -> void:
    if not r.has("players") or dt <= 0.0:
        return
    if not r.art.is_visible_in_tree() or r.source.get_tree().paused:
        _silence(r)
        return
    var yaw_rate := absf(turn)/dt
    # Counter-rotating tracks still move when the hull pivots in place.
    var speed := maxf(absf(travel)/dt,yaw_rate*1.45)
    var blend := 1.0-exp(-dt*8.0)
    r.speed = lerpf(r.speed,minf(speed,18.0),blend)
    r.steering = lerpf(r.steering,smoothstep(0.06,0.85,yaw_rate),blend)
    r.motion_mix = lerpf(r.motion_mix,smoothstep(0.055,0.65,speed),blend)
    var moving: float = r.motion_mix
    var load_k := clampf(r.speed/10.0,0.0,1.0)
    var engine := (0.25+0.15*load_k)*moving
    # Mix A uses 0.25 at equal RMS. Add up to 3 dB in tight turns.
    var tracks := engine*0.25*db_to_linear(3.0*r.steering)
    var id: int = r.source.get_instance_id()
    _voice(r.players[0],0.15*(1.0-moving),0.86,id)
    _voice(r.players[1],engine,0.89+0.16*load_k,id)
    _voice(r.players[2],tracks,0.74+0.38*load_k,id)

func _silence(r: Dictionary) -> void:
    if is_instance_valid(r.get("ramp_audio")):
        r.ramp_audio.stop()
    for p in r.get("players",[]):
        if is_instance_valid(p) and p.playing:
            p.stop()

const RAMP_SECONDS := 0.55
var _ramp_samples := {}

func _load_ramp_audio(api) -> void:
    if not api.has_method("load_audio"):
        return
    for direction in [1,-1]:
        var file := "sounds/Rampe-B-Oeffnen.wav" if direction==1 else "sounds/Rampe-B-Schliessen.wav"
        var wav := api.load_audio(file) as AudioStreamWAV
        if wav == null:
            _report("Heckklappenton fehlt: "+file)
            continue
        wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
        _ramp_samples[direction] = wav

var _shots := {}

func _load_shots(api) -> void:
    if not api.has_method("load_audio"):
        return
    var counts := {"20mm":5,"MG3":8,"MILAN":1}
    for weapon in counts:
        var bank := []
        for i in counts[weapon]:
            var path := "sounds/MILAN-C.wav" if weapon=="MILAN" else "sounds/%s-B-%d.wav" % [weapon,i+1]
            var sample := api.load_audio(path) as AudioStreamWAV
            if sample == null:
                _report("Schussgeräusch fehlt: "+path)
                continue
            sample.loop_mode = AudioStreamWAV.LOOP_DISABLED
            bank.append(sample)
        if not bank.is_empty():
            _shots[weapon] = bank

func _shot(weapon: String, id: int) -> void:
    if not _wanted or not _shots.has(weapon) or not _rigs.has(id):
        return
    var r: Dictionary = _rigs[id]
    if not is_instance_valid(r.art) or not r.art.is_visible_in_tree() or r.source.get("dead"):
        return
    var game = _api.get_game() if _api.has_method("get_game") else null
    if is_instance_valid(game) and is_instance_valid(game.get("audio")) and game.audio.get("enabled") == false:
        return
    var tip: Node3D
    match weapon:
        "MILAN": tip = r.milan.get_node_or_null("MILAN_Exit")
        "20mm": tip = r.tip
        "MG3": tip = r.source.bw_mg
    if not is_instance_valid(tip):
        return
    var pool: Array = r.voices[weapon]
    var speaker: AudioStreamPlayer3D
    for candidate in pool:
        if not candidate.playing:
            speaker = candidate
            break
    if not speaker:
        if pool.size() >= 9:
            speaker = pool.pop_front()
            speaker.stop()
        else:
            speaker = AudioStreamPlayer3D.new()
            speaker.name = "BW"+weapon+str(pool.size())
            speaker.bus = _drive_bus
            speaker.unit_size = 34.0
            speaker.max_distance = 420.0
            speaker.max_db = -9.33 if weapon == "MG3" else -2.0
            speaker.volume_db = speaker.max_db
            r.art.add_child(speaker)
            speaker.top_level = true
        pool.append(speaker)
    speaker.global_position = tip.global_position
    var bank: Array = _shots[weapon]
    speaker.stream = bank[r.sequence[weapon]]
    r.sequence[weapon] = (r.sequence[weapon]+1)%bank.size()
    speaker.play()

func _mod_init(api) -> void:
    # Run after the default-priority HUD has populated its vehicle card.
    process_priority = 1000
    _api = api
    if api.has_method("load_script"):
        var logic = api.load_script("balance.gd")
        if logic:
            _balance = logic.new()
        var ui = api.load_script("display.gd")
        if ui:
            _display = ui.new()
            _display.setup(api.mod_dir,_balance.tool_id() if _balance else 36,_balance)
            _display.bundle = get_parent()
    _load_drive_audio(api)
    _load_ramp_audio(api)
    _load_shots(api)
    # SE queues the old instance for deletion during a same-frame reload.
    if name.begins_with("@"):
        get_tree().process_frame.connect(_restore_name, CONNECT_ONE_SHOT)
    _toggle(true)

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
    _geometry.clear()
    if is_instance_valid(_wreck_template):
        _wreck_template.free()
    _wreck_template = null
    _drive_samples.clear()
    _shots.clear()
    _ramp_samples.clear()
    _balance = null
    _display = null
    _api = null

func _exit_tree() -> void:
    _mod_unload()

func _bradley(v: Node3D) -> bool:
    if v.has_meta(&"bw_unit_id"):
        return false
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
        _paint_marder(_template)
        _load_variants()
    if _wrecks.has(v.get_instance_id()):
        _release_wreck(v.get_instance_id())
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
        "source":v, "art":art, "lod":0, "hull":hull, "old":old, "yaw":yaw, "barrel":barrel,
        "turret":hull.get_node("Turret"), "gun":hull.get_node("Turret/Gun"),
        "milan":hull.get_node("Turret/MILAN"),
        "tip":hull.get_node("Turret/Gun/Muzzle"),
        "muzzle":v.get("_mg_muzzle") as Node3D,
        "fx":null, "cursor":0, "rounds":0, "flash_time":0.0
    }
    var r: Dictionary = _rigs[v.get_instance_id()]
    r.voices = {"20mm":[],"MG3":[],"MILAN":[]}
    r.sequence = {"20mm":0,"MG3":0,"MILAN":0}
    _setup_running_gear(r,hull)
    _attach_drive(r)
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
        v.bw_sound = _shot.bind(v.get_instance_id())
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
    r.ramp_direction = 0
    r.ramp_audio = null
    if is_instance_valid(r.door) and not _ramp_samples.is_empty():
        var speaker := AudioStreamPlayer3D.new()
        speaker.name = "BWRamp"
        speaker.bus = _drive_bus
        speaker.unit_size = 22.0
        speaker.max_distance = 105.0
        # Same ramp-to-idle ratio as the approved B preview.
        speaker.volume_db = linear_to_db(0.15/0.32)
        speaker.max_db = speaker.volume_db
        r.door.add_child(speaker)
        r.ramp_audio = speaker

func _ramp_motion(r: Dictionary, target: float, dt: float) -> void:
    if dt <= 0.0:
        return
    var before: float = r.open
    r.open = move_toward(before,target,dt/RAMP_SECONDS)
    r.door.rotation.x = 1.47*smoothstep(0,1,r.open)
    var direction := int(signf(r.open-before))
    if direction == r.ramp_direction:
        return
    r.ramp_direction = direction
    var speaker: AudioStreamPlayer3D = r.ramp_audio
    if direction == 0 or not is_instance_valid(speaker):
        return
    speaker.stop()
    if not _ramp_samples.has(direction) or not r.door.is_visible_in_tree() or get_tree().paused:
        return
    var game = _api.get_game() if _api.has_method("get_game") else null
    if is_instance_valid(game) and is_instance_valid(game.get("audio")) and game.audio.get("enabled") == false:
        return
    speaker.stream = _ramp_samples[direction]
    # A reversal partway through the stroke must still land on the end stop.
    speaker.play((before if direction>0 else 1.0-before)*RAMP_SECONDS)

func _animate_hull(r: Dictionary, dt: float) -> void:
    var before: Transform3D = r.last_pose
    var now: Transform3D = r.source.global_transform
    r.last_pose = now
    var motion := now.origin - before.origin
    var travel := motion.dot(-(now.basis.z + before.basis.z).normalized())
    var turn := before.basis.z.signed_angle_to(now.basis.z, now.basis.y.normalized())
    var continuous := motion.length() < maxf(2.0,dt*40.0) and absf(turn)<1.2
    _drive(r,travel if continuous else 0.0,turn if continuous else 0.0,dt)
    if continuous:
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
        r.hold_open = maxf(r.hold_open,RAMP_SECONDS)
    if moving:
        r.hold_open = 0.0
    _ramp_motion(r,1.0 if r.hold_open>0 else 0.0,dt)
    r.hold_open = maxf(0,r.hold_open-dt)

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

# Store only shared meshes. The live skeleton, audio, track materials and
# weapon markers must keep their identity when the camera moves.
var _geometry := {}
var _wreck_template: Node3D
var _wrecks := {}
var _detail_timer := 0.0

func _load_variants() -> void:
    var hull := _template.find_child("Hull",true,false) as MeshInstance3D
    if not hull:
        return
    var parts := [hull]
    parts.append_array(hull.find_children("*","MeshInstance3D",true,false))
    for part in parts:
        _geometry[hull.get_path_to(part)] = [part.mesh]
    for level in [1,2]:
        var scene := _api.load_gltf("Marder-LOD%d.glb" % level) as Node3D
        var root := scene.find_child("Hull",true,false) if scene else null
        for path in _geometry:
            var levels: Array = _geometry[path]
            var part := root.get_node_or_null(path) as MeshInstance3D if root else null
            var mesh: Mesh = levels.back()
            if part and part.mesh and part.mesh.get_surface_count()==mesh.get_surface_count():
                mesh = part.mesh
                for slot in mesh.get_surface_count():
                    mesh.surface_set_material(slot,levels[0].surface_get_material(slot))
            else:
                _api.log_warn("Marder LOD%d: missing part %s, keeping previous mesh" % [level,path])
            levels.append(mesh)
        if scene:
            scene.free()
    _wreck_template = _api.load_gltf("Marder-Wreck.glb") as Node3D

func _set_detail(r: Dictionary, distance: float) -> void:
    # Same thresholds as Patria. Hysteresis avoids swapping at every camera jitter.
    var level := 0 if distance < (32 if r.lod==0 else 28) else (1 if distance < (85 if r.lod<2 else 78) else 2)
    if r.lod==level:
        return
    for path in _geometry:
        var part := r.hull.get_node_or_null(path) as MeshInstance3D
        if not part:
            continue
        var overrides := []
        for slot in part.get_surface_override_material_count():
            overrides.append(part.get_surface_override_material(slot))
        part.mesh = _geometry[path][level]
        for slot in overrides.size():
            if overrides[slot]:
                part.set_surface_override_material(slot,overrides[slot])
    r.lod=level

func _place_wreck(id: int, r: Dictionary) -> bool:
    if not is_instance_valid(_wreck_template) or not is_instance_valid(r.source) or not is_instance_valid(r.art):
        return false
    var v: Node3D = r.source
    if not v.is_inside_tree() or not v.get("dead") or v.is_queued_for_deletion() or not r.art.is_inside_tree():
        return false
    var wreck := _wreck_template.duplicate() as Node3D
    wreck.name = "BundeswehrMarderWreck"
    wreck.transform = v.global_transform.affine_inverse() * r.art.global_transform
    v.add_child(wreck)
    _wrecks[id] = {"source":v,"wreck":wreck,"old":r.old}
    return true

func _release_wreck(id: int) -> void:
    var entry: Dictionary = _wrecks[id]
    _wrecks.erase(id)
    if is_instance_valid(entry.wreck):
        entry.wreck.hide()
        entry.wreck.queue_free()
    _restore_layers(entry.old)

func _restore_layers(old: Dictionary) -> void:
    for mesh in old:
        if is_instance_valid(mesh) and mesh.layers == 0:
            mesh.layers = old[mesh]

func _update_detail() -> void:
    for id in _wrecks.keys():
        var v = _wrecks[id].source
        if not is_instance_valid(v) or not v.is_inside_tree() or not v.get("dead"):
            _release_wreck(id)
    if _rigs.is_empty() or not is_inside_tree():
        return
    var cam := get_viewport().get_camera_3d()
    if not cam:
        return
    for r in _rigs.values():
        if is_instance_valid(r.source) and r.source.is_inside_tree() and is_instance_valid(r.hull):
            var distance := cam.size if cam.projection==Camera3D.PROJECTION_ORTHOGONAL else cam.global_position.distance_to(r.source.global_position)
            _set_detail(r,distance)

func _restore(id: int, allow_wreck := true) -> void:
    var r: Dictionary = _rigs[id]
    _rigs.erase(id)
    var destroyed := allow_wreck and _place_wreck(id,r)
    for pool in r.voices.values():
        for speaker in pool:
            if is_instance_valid(speaker):
                speaker.stop()
    _silence(r)
    if _balance:
        _balance.detach(r)
    if is_instance_valid(r.muzzle) and r.has("original"):
        r.muzzle.position = r.original
    if is_instance_valid(r.art):
        r.art.visible = false
        r.art.queue_free()
    if not destroyed:
        _restore_layers(r.old)

func _restore_all() -> void:
    for id in _wrecks.keys():
        _release_wreck(id)
    _clear_leopards({})
    if _display:
        _display.restore()
    if _balance:
        _balance.pricing(false)
    if is_instance_valid(_battle) and _battle.child_entered_tree.is_connected(_on_spawn):
        _battle.child_entered_tree.disconnect(_on_spawn)
    _battle = null
    for id in _rigs.keys():
        _restore(id,false)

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
    if is_instance_valid(shooter) and not shooter.get("net_puppet") and _rigs.get(shooter.get_instance_id(),{}).get("tuned",false) and _api.is_in_match():
        _balance.fit_round(shell)

func _launch(rocket, pool, cursor) -> void:
    if not _wanted or not is_instance_valid(rocket) or not rocket.is_inside_tree() or not rocket.get("tow"):
        return
    if not _api.is_in_match() or rocket.get("net_cosmetic"):
        return
    var owner_node = rocket.get("shooter")
    if not is_instance_valid(owner_node) or owner_node.get("net_puppet") or not _rigs.has(owner_node.get_instance_id()):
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
    # A deferred spawn callback may repeat for the same node in one frame.
    var frame := Engine.get_process_frames()
    if r.get("last_rocket") != rocket.get_instance_id() or r.get("launch_frame") != frame:
        r.last_rocket = rocket.get_instance_id()
        r.launch_frame = frame
        _shot("MILAN",owner_node.get_instance_id())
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
    if not _api.is_in_match():
        if not _leopards.is_empty() or not _rigs.is_empty() or is_instance_valid(_battle) or (_display and is_instance_valid(_display.game)):
            _restore_all()
        _kind_by_script.clear()
        return
    var matched := {}
    var tanks := {}
    if _display:
        _display.bind_game(_api.get_game())
    if _balance:
        _balance.pricing(true)
        _drive_bus = _balance.effects_bus()
    for v in _api.get_vehicles():
        if not is_instance_valid(v) or not v is Node3D or not v.is_inside_tree() or v.get("dead"):
            continue
        var gepard := _is_gepard(v)
        if gepard or (v.get("kind")==7 and v.has_node("Model/Sprung/Hull")):
            var key: int = v.get_instance_id()
            tanks[key] = true
            if not gepard or not _leopards.has(key):
                _paint_vehicle(v,key,gepard)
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
    _clear_leopards(tanks)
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
    _detail_timer -= delta
    if _detail_timer <= 0.0:
        _detail_timer = 0.12
        _update_detail()
    _ui_timer -= delta
    if _display and _ui_timer > 0.0 and is_instance_valid(_display.game) and _api.is_in_match():
        _display.refresh_selection(_rigs)
    if _display and _ui_timer <= 0.0:
        _ui_timer = 0.10
        if _api.is_in_match():
            _display.refresh(_rigs)
        elif not _api.is_online_mp():
            _display.army_menu(get_tree().root)

# Local coordinates keep the paint attached during turret rotation and recoil.
var _leopards := {}
var _paint_shader: Shader
const LEO_PAINT = """
shader_type spatial;
render_mode depth_draw_never, blend_mix, cull_back;
uniform mat4 part_to_body;
uniform bool hull;
uniform bool textured;
uniform float cross_side = 1.53;
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 body;
varying vec3 facing;

void vertex() {
    body = (part_to_body * vec4(VERTEX,1.0)).xyz;
    facing = normalize(mat3(part_to_body) * NORMAL);
}
void fragment() {
    vec3 p = body;
    if (hull && p.y < 0.81) { discard; }
    vec2 q = vec2(p.z + 0.63*p.x, p.y + 0.52*p.x - 0.22*p.z);
    q += 0.16*sin(q.yx*4.2 + 0.65*sin(q*5.2)) + 0.037*sin(q.yx*15.0);
    float field = sin(q.x*2.7 + q.y*1.7) + 0.71*cos(q.y*4.8 - q.x*1.9) + 0.43*sin(q.x*4.9 + q.y*3.4);
    float aa = clamp(fwidth(field),0.018,0.28);
    vec3 paint = mix(vec3(0.040,0.061,0.029),vec3(0.090,0.042,0.022),smoothstep(0.69-aa,0.69+aa,field));
    paint = mix(paint,vec3(0.009,0.011,0.010),1.0-smoothstep(-0.88-aa,-0.88+aa,field));
    float luma = textured ? dot(texture(detail,UV).rgb,vec3(0.30,0.59,0.11)) : 0.20;
    float coverage = smoothstep(0.01,0.066,luma);
    ALBEDO = paint * clamp(0.47+2.55*luma,0.5,1.65);
    ALPHA = 0.92*coverage;
    ROUGHNESS = 0.83;
    if (hull && abs(p.x)>cross_side && abs(facing.x)>0.52) {
        vec2 d = abs(vec2(p.z+0.68,p.y-1.32));
        float bar = min(d.x,d.y);
        float extent = max(d.x,d.y);
        float edge = clamp(fwidth(bar),0.002,0.025);
        float mask = 1.0-smoothstep(-edge,edge,max(bar-0.085,extent-0.232));
        float rim = smoothstep(0.052-edge,0.052+edge,bar);
        ALBEDO = mix(ALBEDO,vec3(mix(0.005,0.78,rim)),mask);
        ALPHA = mix(ALPHA,1.0,mask);
    }
}
"""

func _is_gepard(v: Node3D) -> bool:
    if v.has_meta(&"ctd_shilka"):
        return false
    var hull := v.get_node_or_null("Model/Sprung/Hull") as MeshInstance3D
    if not hull or not hull.mesh:
        return false
    if hull.mesh.resource_path.contains("/gepard.scn::"):
        return true
    # LOD replacements can lose the stock mesh path.
    var turret := v.get_node_or_null("Model/Sprung/Turret")
    return turret != null and turret.has_node("GunL") and turret.has_node("GunR") and turret.has_node("Radar") and turret.has_node("Tracker")

func _paint_vehicle(v: Node3D, key: int, gepard: bool) -> void:
    var root := v.get_node("Model/Sprung") as Node3D
    var changes: Array = _leopards.get(key,[])
    # The game can reset individual surface overrides during a match.
    # Retain healthy passes and never restore a stale material over a newer one.
    for index in range(changes.size()-1,-1,-1):
        var saved = changes[index]
        var node = saved[0]
        if not is_instance_valid(node) or not node.mesh or saved[1]>=node.mesh.get_surface_count() or node.get_surface_override_material(saved[1])!=saved[3]:
            changes.remove_at(index)
        elif saved[3].next_pass!=saved[4]:
            changes.remove_at(index)
    var paths := ["Hull","Turret/Mesh","Turret/Gun/Mesh"]
    if gepard:
        paths = ["Hull"]
        var turret := root.get_node_or_null("Turret")
        if turret:
            if turret is MeshInstance3D:
                paths.append("Turret")
            for mesh in turret.find_children("*","MeshInstance3D",true,false):
                if mesh.mesh and (mesh.mesh.resource_path.contains("/gepard.scn::") or mesh.name == &"Mesh"):
                    paths.append(str(root.get_path_to(mesh)))
    for path in paths:
        var part := root.get_node_or_null(path) as MeshInstance3D
        if not part or not part.mesh:
            continue
        for slot in part.mesh.get_surface_count():
            var base := part.get_active_material(slot) as ShaderMaterial
            if not base or part.material_override or "glass" in base.resource_name.to_lower():
                continue
            if base.next_pass and (gepard or (_paint_shader and base.next_pass is ShaderMaterial and base.next_pass.shader==_paint_shader)):
                continue
            if not _paint_shader:
                _paint_shader = Shader.new()
                _paint_shader.code = LEO_PAINT
            var paint := ShaderMaterial.new()
            paint.shader = _paint_shader
            var local := root.global_transform.affine_inverse()*part.global_transform
            paint.set_shader_parameter("part_to_body",local)
            paint.set_shader_parameter("hull",path=="Hull")
            var tex = base.get_shader_parameter("albedo_tex")
            paint.set_shader_parameter("cross_side",1.20 if gepard else 1.53)
            paint.set_shader_parameter("textured",tex is Texture2D)
            if tex is Texture2D:
                paint.set_shader_parameter("detail",tex)
            var painted := base.duplicate() as ShaderMaterial
            paint.next_pass = base.next_pass
            painted.next_pass = paint
            changes.append([part,slot,part.get_surface_override_material(slot),painted,paint])
            part.set_surface_override_material(slot,painted)
    if changes.is_empty():
        _leopards.erase(key)
    else:
        _leopards[key] = changes

func _clear_leopards(active: Dictionary) -> void:
    for key in _leopards.keys():
        if active.has(key):
            continue
        for entry in _leopards[key]:
            var part = entry[0]
            if is_instance_valid(part) and part.mesh and entry[1]<part.mesh.get_surface_count() and part.get_surface_override_material(entry[1])==entry[3]:
                part.set_surface_override_material(entry[1],entry[2])
        _leopards.erase(key)

# Use the Leopard palette in the Marder's rest pose. Each moving part keeps
# its original projection when it turns, elevates, or opens.
const MARDER_PAINT = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D finish_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform mat4 rest_pose;
varying vec3 rest_position;
void vertex() {
    rest_position = (rest_pose * vec4(VERTEX, 1.0)).xyz;
}
vec3 marder_finish(vec3 base, vec3 p) {
    vec2 q = vec2(p.z + 0.63*p.x, p.y + 0.52*p.x - 0.22*p.z);
    q += 0.16*sin(q.yx*4.2 + 0.65*sin(q*5.2)) + 0.037*sin(q.yx*15.0);
    float field = sin(q.x*2.7 + q.y*1.7) + 0.71*cos(q.y*4.8 - q.x*1.9) + 0.43*sin(q.x*4.9 + q.y*3.4);
    float aa = clamp(fwidth(field),0.018,0.28);
    vec3 paint = mix(vec3(0.040,0.061,0.029),vec3(0.090,0.042,0.022),smoothstep(0.69-aa,0.69+aa,field));
    paint = mix(paint,vec3(0.009,0.011,0.010),1.0-smoothstep(-0.88-aa,-0.88+aa,field));
    float luma = dot(base,vec3(0.30,0.59,0.11));
    float mask = smoothstep(0.007,0.048,luma)*(1.0-smoothstep(0.29,0.54,luma));
    mask *= smoothstep(0.005,0.035,max(base.g,base.r)-base.b);
    // Keep grey engine grilles darker than the surrounding upper glacis.
    float deck = smoothstep(0.65,1.05,-p.z)*(1.0-smoothstep(1.05,1.52,abs(p.x)));
    vec3 surface = mix(base,paint*clamp(0.16+5.1*luma,0.22,2.1),mask);
    return mix(surface,base*0.17,deck*(1.0-mask));
}
void fragment() {
    ALBEDO = marder_finish(texture(finish_map,UV).rgb,rest_position);
    ROUGHNESS = 0.79;
    METALLIC = 0.12;
    if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
"""

func _paint_marder(model: Node3D) -> void:
    var hull := model.find_child("Hull",true,false) as MeshInstance3D
    if not hull:
        return
    var shader := Shader.new()
    shader.code = MARDER_PAINT
    for path in [".","Ramp","Turret","Turret/Gun"]:
        var part := hull.get_node_or_null(path) as MeshInstance3D
        if not part or not part.mesh:
            continue
        var pose := Transform3D.IDENTITY
        var current: Node3D = part
        while current != hull:
            pose = current.transform * pose
            current = current.get_parent_node_3d()
        for slot in part.mesh.get_surface_count():
            var base := part.get_active_material(slot) as StandardMaterial3D
            if not base or not base.albedo_texture:
                continue
            var paint := ShaderMaterial.new()
            paint.shader = shader
            paint.set_shader_parameter("finish_map",base.albedo_texture)
            paint.set_shader_parameter("rest_pose",pose)
            part.set_surface_override_material(slot,paint)

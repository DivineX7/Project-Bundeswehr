extends Node

# Cosmetic only. Keep the existing weapon node, visibility, skeleton and gameplay.
var gun_pose := Transform3D(Basis(Vector3.UP, .24) * Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(.003, .071, .097))
var api
var rigs := {}
var fallen := {}
var failed := false
var weapon: Mesh
var g28: Mesh
var g28_failed := false
var snipers := {}
var mg3: Mesh
var mg3_failed := false
var gunners := {}
var mg3_samples: Array[AudioStreamWAV] = []
var g36_samples: Array[AudioStreamWAV] = []
var g36_checked := false
var rifles := {}
var mg3_audio_checked := false
# The stock sniper mesh points along +Z. Keep the grip at the hand pivot.
var g28_pose := Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT).scaled(Vector3.ONE * .057), Vector3(0, -.011, 0))
var fabric: Texture2D
var shader: Shader
var west_shader: Shader
var west_map: Texture2D
var skins := {}
var reported := false

func _mod_unload():
    set_process(false)
    restore_all()
    api = null

func _exit_tree():
    restore_all()

func _texture(path: String, width: int, expected: int, height := 1024) -> ImageTexture:
    var data := FileAccess.get_file_as_bytes(api.mod_dir.path_join(path))
    if data.size() != expected:
        return null
    var image := Image.create_from_data(width, height, true, Image.FORMAT_DXT1, data)
    return ImageTexture.create_from_image(image)

func _prepare_swat() -> bool:
    if shader:
        return true
    fabric = _texture("Flecktarn.dxt1", 1024, 699064)
    var code := FileAccess.get_file_as_string(api.mod_dir.path_join("uniform.gdshader"))
    if not fabric or code.is_empty():
        return false
    shader = Shader.new()
    shader.code = code
    return true

func _prepare(source: BaseMaterial3D) -> bool:
    var atlas := _texture("G36.dxt1", 1536, 1048592)
    if not atlas:
        return false
    var model = api.load_gltf("G36.glb")
    if not model:
        return false
    var meshes = model.find_children("*", "MeshInstance3D", true, false)
    var mesh: Mesh = meshes[0].mesh if meshes.size() == 1 else null
    model.free()
    if not mesh or mesh.get_surface_count() != 1 or mesh.surface_get_array_index_len(0) != 6510:
        return false
    var mat = source.duplicate()
    mat.albedo_texture = atlas
    mat.metallic_specular = .24
    mat.roughness = .76
    mesh.surface_set_material(0, mat)
    weapon = mesh
    return true

func _skin(node: MeshInstance3D, helmet: bool) -> ShaderMaterial:
    var src := node.get_active_material(0) as ShaderMaterial
    if not src:
        return null
    var base = src.get_shader_parameter("albedo_tex")
    var normal = src.get_shader_parameter("normal_tex")
    if not base is Texture2D or not normal is Texture2D or not base.resource_path.ends_with("/Swat_0.png"):
        return null
    var key := [base, normal, helmet]
    if not skins.has(key):
        var mat := ShaderMaterial.new()
        mat.shader = shader
        mat.set_shader_parameter("base_tex", base)
        mat.set_shader_parameter("normal_tex", normal)
        mat.set_shader_parameter("uniform_map", fabric)
        mat.set_shader_parameter("helmet", helmet)
        skins[key] = mat
    return skins[key]

# Helmet and belt share UVs. Classify once in the mesh's unanimated pose.
func _helmet_mask(mesh: Mesh) -> ImageTexture:
    var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var rows := ceili(vertices.size() / 256.0)
    var data := PackedByteArray()
    data.resize(256 * rows)
    for i in vertices.size():
        var p := vertices[i]
        if p.y > 1.63 and absf(p.x) < .19:
            data[i] = 255
    return ImageTexture.create_from_image(Image.create_from_data(256, rows, false, Image.FORMAT_R8, data))

func _west_skin(body: MeshInstance3D) -> ShaderMaterial:
    var src := body.get_active_material(0) as BaseMaterial3D
    if not src or not src.albedo_texture:
        return null
    var base := src.albedo_texture
    if not base.resource_path.ends_with("/West/west_mc_atlas.png"):
        return null
    if not west_map:
        west_map = _texture("West.dxt1", 1024, 873840, 1280)
        if not west_map:
            return null
    if not west_shader:
        west_shader = Shader.new()
        west_shader.code = FileAccess.get_file_as_string(api.mod_dir.path_join("west.gdshader"))
    var key := [base, src.detail_mask, src.detail_albedo, src.detail_enabled, body.mesh if src.detail_enabled else null]
    if not skins.has(key):
        var mat := ShaderMaterial.new()
        mat.shader = west_shader
        if src.detail_enabled:
            mat.set_shader_parameter("helmet_mask", _helmet_mask(body.mesh))
        mat.set_shader_parameter("base_tex", base)
        mat.set_shader_parameter("uniform_map", west_map)
        mat.set_shader_parameter("tape", src.detail_mask)
        mat.set_shader_parameter("team_color", src.detail_albedo)
        mat.set_shader_parameter("has_tape", src.detail_enabled and src.detail_mask != null and src.detail_albedo != null)
        skins[key] = mat
    return skins[key]

func _rifle(model) -> MeshInstance3D:
    if failed:
        return null
    var gun = model.find_child("blue_ac_g0", true, false) as MeshInstance3D
    if not gun or not gun.mesh or gun.mesh.get_surface_count() != 1:
        return null
    var original = gun.get_active_material(0) as BaseMaterial3D
    if not original:
        return null
    if not weapon and not _prepare(original):
        failed = true
        api.log_warn("G36 missing. Keeping the original weapons.")
        return null
    return gun

# Keep the game's separate loaded round, sling, grip markers and firing logic.
var pzf_meshes := {}
var pzf_slots := {}
var pzf_failed := false

func _load_pzf() -> bool:
    if pzf_failed or not pzf_meshes.is_empty():
        return not pzf_failed
    var model = api.load_gltf("PzF3.glb")
    if model:
        for part in model.find_children("*", "MeshInstance3D", true, false):
            var mesh: Mesh = part.mesh
            if part.name not in [&"Launcher", &"Rocket"] or not mesh or mesh.get_surface_count() != 1:
                continue
            var mat := mesh.surface_get_material(0) as BaseMaterial3D
            if mat and mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
                mat.vertex_color_use_as_albedo = true
                pzf_meshes[part.name] = mesh
        model.free()
    if pzf_meshes.size() != 2:
        pzf_meshes.clear()
        pzf_failed = true
        api.log_warn("Panzerfaust 3 missing or incompatible. Keeping the original RPG.")
    return not pzf_failed

# The two cosmetic spares share one mesh and the loaded round's material.
var reserve_mesh: ArrayMesh

func _reserve_piece(st: SurfaceTool, shape: PrimitiveMesh, at: Vector3, color: Color):
    var a = shape.get_mesh_arrays()
    for i in a[Mesh.ARRAY_INDEX]:
        st.set_normal(a[Mesh.ARRAY_NORMAL][i])
        st.set_color(color)
        st.add_vertex(a[Mesh.ARRAY_VERTEX][i] + at)


func _reserve_geometry():
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var black := Color(.014,.017,.019)
    var steel := Color(.083,.092,.098)
    var brass := Color(.68,.53,.138)
    var rim := Color(.88,.72,.24)
    # Short brass tail with a dark collar and a ribbed end, in model space.
    for band in [
        [-.006,.012,.040,black],[-.016,.008,.032,steel],
        [-.058,.078,.029,brass],[-.031,.004,.030,black],
        [-.036,.003,.030,rim],[-.086,.004,.030,rim],
        [-.094,.008,.028,black],[-.141,.088,.021,brass],
        [-.101,.006,.029,steel],[-.139,.005,.029,black],
        [-.177,.006,.029,steel],[-.185,.009,.029,brass],
        [-.192,.005,.032,rim],[-.196,.003,.030,black]
    ]:
        var ring := CylinderMesh.new()
        ring.rings = 0
        ring.radial_segments = 24
        ring.height = band[1]
        ring.top_radius = band[2]
        ring.bottom_radius = band[2]
        _reserve_piece(st, ring, Vector3.UP * band[0], band[3])
    var rib := CylinderMesh.new()
    rib.rings = 0
    rib.radial_segments = 6
    rib.height = .082
    rib.top_radius = .0032
    rib.bottom_radius = .0032
    for i in 8:
        var angle := TAU * i / 8.0
        _reserve_piece(st, rib, Vector3(.026*cos(angle),-.139,.026*sin(angle)), steel)
    # Keep the attachment behind the cartridge, leaving the brass visible.
    var strap := BoxMesh.new()
    strap.size = Vector3(.046,.032,.102)
    for y in [.086,-.073]:
        _reserve_piece(st, strap, Vector3(0,y,.077), black)
    st.index()
    reserve_mesh = st.commit()
    reserve_mesh.surface_set_material(0, pzf_meshes[&"Rocket"].surface_get_material(0))

var reserve_slots := {}

func _fit_reserves(carrier: MeshInstance3D, active: Dictionary):
    var rounds := []
    for i in 3:
        var part := carrier.get_node_or_null("SpareRound%d" % i) as MeshInstance3D
        if not part or not part.mesh or not part.mesh.resource_path.begins_with("res://Assets/models/rpg7.glb::"):
            return
        rounds.append(part)
    if not _load_pzf():
        return
    if not reserve_mesh:
        _reserve_geometry()
    for i in 3:
        var part: MeshInstance3D = rounds[i]
        var key := part.get_instance_id()
        active[key] = true
        if reserve_slots.has(key):
            continue
        var tube: MeshInstance3D
        if i < 2:
            # Follow stock carrier motion and visibility without moving gameplay nodes.
            tube = MeshInstance3D.new()
            tube.name = "PzF3Reserve"
            tube.mesh = reserve_mesh
            tube.layers = part.layers
            var pose := Transform3D((Basis(Vector3.BACK, .215) * Basis(Vector3.RIGHT, -.02)).scaled(Vector3.ONE * .895),
                Vector3(.044 + i * .112, .246, -.168))
            tube.transform = part.transform.affine_inverse() * pose
            part.add_child(tube)
            var head := MeshInstance3D.new()
            head.mesh = pzf_meshes[&"Rocket"]
            head.layers = part.layers
            head.rotation.x = -PI / 2
            tube.add_child(head)
        reserve_slots[key] = [part, part.layers, tube]
        part.layers = 0

func _restore_reserve(key):
    var slot = reserve_slots[key]
    reserve_slots.erase(key)
    if is_instance_valid(slot[2]):
        slot[2].free()
    if is_instance_valid(slot[0]) and slot[0].layers == 0:
        slot[0].layers = slot[1]

func _fit_pzf(s, active: Dictionary):
    if pzf_failed:
        return
    for part in s.find_children("*", "MeshInstance3D", true, false):
        if part.name == &"RocketCarrier":
            _fit_reserves(part, active)
            continue
        if part.name not in [&"Launcher", &"Rocket"] or not part.mesh:
            continue
        var key = part.get_instance_id()
        if pzf_slots.has(key):
            if part.mesh == pzf_slots[key].replacement:
                active[key] = true
                continue
            pzf_slots.erase(key)
        if not part.mesh.resource_path.begins_with("res://Assets/models/rpg7.glb::") or part.mesh.get_surface_count() != 1:
            continue
        if not _load_pzf():
            return
        active[key] = true
        pzf_slots[key] = {"part": part, "mesh": part.mesh, "replacement": pzf_meshes[part.name],
            "override": part.material_override, "surface": part.get_surface_override_material(0)}
        part.mesh = pzf_meshes[part.name]
        part.material_override = null
        part.set_surface_override_material(0, null)

func release_unused_launchers(active: Dictionary):
    for key in pzf_slots.keys():
        if not active.has(key):_restore_pzf(key)
    for key in reserve_slots.keys():
        if not active.has(key):_restore_reserve(key)

func _restore_pzf(key):
    var slot = pzf_slots[key]
    pzf_slots.erase(key)
    if is_instance_valid(slot.part) and slot.part.mesh == slot.replacement:
        slot.part.mesh = slot.mesh
        slot.part.material_override = slot.override
        slot.part.set_surface_override_material(0, slot.surface)

func _load_mg3() -> bool:
    if mg3:
        return true
    if mg3_failed:
        return false
    var model = api.load_gltf("MG3.glb")
    if model:
        var parts = model.find_children("*", "MeshInstance3D", true, false)
        if parts.size() == 1 and parts[0].mesh and parts[0].mesh.get_surface_count() == 1:
            var mesh: Mesh = parts[0].mesh
            if mesh.surface_get_array_index_len(0) == 72798:
                var mat := mesh.surface_get_material(0) as BaseMaterial3D
                if mat and mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
                    mat.vertex_color_use_as_albedo = true
                    mg3 = mesh
        model.free()
    if not mg3:
        mg3_failed = true
        api.log_warn("MG3 missing or incompatible. Keeping the original machine gun.")
    return mg3 != null

# Both barrels point along +Z. Match the stock palm and muzzle (Y .065, Z .841).
const MG3_POSE := Transform3D(Basis(Vector3(.94,0,0), Vector3(0,.94,0), Vector3(0,0,.94)), Vector3(0,-.034,-.05))

var mg3_original
var mg3_router
var mg3_output

# Preserve the active sound banks, pending events, counters and user settings.
func _copy_audio_state(source, target):
    for prop in mg3_original.get_script().get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            target.set(prop.name, source.get(prop.name))

func _restore_audio():
    if mg3_router != null:
        mg3_router.bw_callback = Callable()
        if is_instance_valid(mg3_output) and mg3_output.gunfire == mg3_router:
            _copy_audio_state(mg3_router, mg3_original)
            mg3_output.gunfire = mg3_original
    mg3_output = null
    mg3_router = null
    mg3_original = null

# Variant B uses seven single attacks. The old double-hit take 1 stays out.
const MG3_ORDER := [4,7,3,5,8,2,6,3,8,4,6,5,2,7]

func load_mg3_samples():
    if not mg3_audio_checked:
        mg3_audio_checked = true
        var clips := {}
        for i in range(2, 9):
            var sample := api.load_audio("sounds/MG3-B-%d.wav" % i) as AudioStreamWAV
            if sample:
                sample.loop_mode = AudioStreamWAV.LOOP_DISABLED
                clips[i] = sample
        for i in MG3_ORDER:
            if clips.has(i):
                mg3_samples.append(clips[i])
        if mg3_samples.is_empty():
            api.log_warn("MG3 sounds missing. Using the original audio.")
    return mg3_samples

func _ensure_audio():
    if not rifles.is_empty() and not g36_checked:
        g36_checked = true
        for i in [1,2]:
            var sample := api.load_audio("sounds/G36-%d.wav" % i) as AudioStreamWAV
            if sample:
                sample.loop_mode = AudioStreamWAV.LOOP_DISABLED
                g36_samples.append(sample)
        if g36_samples.is_empty():
            api.log_warn("G36 sounds missing. Using the original audio.")
    if not gunners.is_empty():load_mg3_samples()
    if (gunners.is_empty() or mg3_samples.is_empty()) and (rifles.is_empty() or g36_samples.is_empty()):
        _restore_audio()
        return
    var game = api.get_game()
    var output = game.get("audio") if is_instance_valid(game) else null
    if not is_instance_valid(output) or not is_instance_valid(output.get("gunfire")):
        return
    if output == mg3_output and output.gunfire == mg3_router:
        return
    _restore_audio()
    # Do not displace another mod's custom mixer.
    if output.gunfire.get_script().resource_path != "res://scripts/fx/gunfire.gd":
        return
    var script = api.load_script("mg3_audio.gd")
    if not script:
        return
    mg3_original = output.gunfire
    mg3_output = output
    mg3_router = script.new(output)
    _copy_audio_state(mg3_original, mg3_router)
    mg3_router.bw_callback = _infantry_shot
    output.gunfire = mg3_router

func _infantry_shot(s, origin: Vector3) -> bool:
    var r = rifles.get(s.get_instance_id())
    if not r:return _mg3_shot(s,origin)
    if s.dead or s.team!=r.team or not s.cls or s.cls.kind!=SoldierClass.Kind.RIFLEMAN or is_instance_valid(s.on_gun):
        return false
    if g36_samples.is_empty() or not is_instance_valid(r.gun) or r.gun.mesh!=weapon:
        return false
    if not mg3_output.enabled:return true
    var speaker = _shot_voice(r.voices,3)
    speaker.global_position = origin
    speaker.volume_db = speaker.max_db
    speaker.stream = g36_samples[r.sequence]
    r.sequence = (r.sequence+1)%g36_samples.size()
    speaker.play()
    return true

func handheld_mg(s) -> bool:
    return s.cls != null and s.cls.kind == SoldierClass.Kind.LMG and s.cls.foot_gunner \
        and not s.cls.heavy_gun and not is_instance_valid(s.get("on_gun"))

func _mg3_shot(s, origin: Vector3) -> bool:
    var r = gunners.get(s.get_instance_id())
    if not r or s.dead or s.team != r.team or not handheld_mg(s):
        return false
    if not is_instance_valid(r.gun) or r.gun.mesh != mg3 or mg3_samples.is_empty():
        return false
    if not mg3_output.enabled:
        return true
    return play_mg3(r,origin,mg3_samples)

func _shot_voice(voices: Array, limit: int) -> AudioStreamPlayer3D:
    for voice in voices:
        if not voice.playing:
            return voice
    var speaker: AudioStreamPlayer3D
    if voices.size() >= limit:
        speaker = voices.pop_front()
        speaker.stop()
    else:
        speaker = AudioStreamPlayer3D.new()
        speaker.bus = MenuMusic.sfx_bus()
        speaker.unit_size = 34.0
        speaker.max_distance = 420.0
        speaker.max_db = -9.33
        add_child(speaker)
    voices.append(speaker)
    return speaker

func play_mg3(r, origin: Vector3, samples, db := 0.0, step := 1) -> bool:
    var speaker = _shot_voice(r.voices,12)
    speaker.global_position = origin
    speaker.volume_db = speaker.max_db + db
    # Vary the opening of each burst without playing extra shots.
    var now := Time.get_ticks_msec()
    if r.last_shot >= 0 and now-r.last_shot > 300:
        r.start = (r.start + 3) % samples.size()
        r.sequence = r.start
    r.last_shot = now
    speaker.stream = samples[r.sequence]
    r.sequence = (r.sequence + step) % samples.size()
    speaker.play()
    return true

func _fit_mg3(s, id):
    if gunners.has(id):
        var current = gunners[id].gun
        if gunners[id].team == s.team and is_instance_valid(current) and current.mesh == mg3 and s.is_ancestor_of(current):
            return
        _restore_mg3(id)
    var gun: MeshInstance3D
    var hidden := []
    for part in s.find_children("*", "MeshInstance3D", true, false):
        if not part.mesh or not part.mesh.resource_path.begins_with("res://Assets/models/pkm.glb::"):
            continue
        if part.name == &"Gun_steel":
            gun = part
        else:
            hidden.append([part, part.layers])
    if not gun or gun.mesh.get_surface_count() != 1 or not _load_mg3():
        return
    gunners[id] = {"team": s.team, "gun": gun, "mesh": gun.mesh, "pose": gun.transform, "hidden": hidden,
        "override": gun.material_override, "surface": gun.get_surface_override_material(0)}
    for slot in hidden:
        slot[0].layers = 0
    gun.mesh = mg3
    gun.material_override = null
    gun.set_surface_override_material(0, null)
    gun.transform = gun.transform * MG3_POSE
    gunners[id].voices = []
    gunners[id].sequence = 0
    gunners[id].start = 0
    gunners[id].last_shot = -1
    if not s.dead:
        _ensure_audio()

func _stop_shots(shooters: Dictionary, id):
    var r = shooters.get(id)
    if not r:
        return null
    shooters.erase(id)
    for voice in r.voices:
        voice.stop()
        voice.queue_free()
    r.voices.clear()
    return r

func _restore_mg3(id):
    _restore_mg3_model(_stop_shots(gunners, id))

func _restore_mg3_model(r):
    for slot in r.hidden:
        if is_instance_valid(slot[0]) and slot[0].layers == 0:
            slot[0].layers = slot[1]
    if is_instance_valid(r.gun) and r.gun.mesh == mg3:
        r.gun.mesh = r.mesh
        r.gun.transform = r.pose
        r.gun.material_override = r.override
        r.gun.set_surface_override_material(0, r.surface)

func _sniper_gun(s) -> MeshInstance3D:
    if s.cls.kind==SoldierClass.Kind.MARKSMAN:
        for gun in s.find_children("blue_ac_g3", "MeshInstance3D", true, false):
            if gun.mesh and gun.mesh.resource_path.begins_with("res://Assets/Rifles/blue_ac_g3.glb::") and gun.mesh.get_surface_count()==1:
                return gun
        return null
    for gun in s.find_children("sniper", "MeshInstance3D", true, false):
        if gun.mesh and gun.mesh.resource_path.begins_with("res://Assets/Rifles/sniper.glb::") and gun.mesh.get_surface_count() == 1:
            return gun
    return null

func _fit_sniper(s, id):
    if g28_failed:
        return
    if snipers.has(id):
        var current = snipers[id].gun
        if is_instance_valid(current) and current.mesh == g28 and s.is_ancestor_of(current) and current.is_inside_tree():
            return
        _restore_sniper(id)
    var gun := _sniper_gun(s)
    if not gun:
        return
    if not g28:
        var model = api.load_gltf("G28.glb")
        if model:
            var parts = model.find_children("*", "MeshInstance3D", true, false)
            if parts.size() == 1 and parts[0].mesh and parts[0].mesh.get_surface_count() == 1:
                g28 = parts[0].mesh
            model.free()
        if not g28:
            g28_failed = true
            api.log_warn("G28 missing or incompatible. Snipers keep their original rifle.")
            return
    snipers[id] = {"gun": gun, "mesh": gun.mesh, "pose": gun.transform,
        "override": gun.material_override, "surface": gun.get_surface_override_material(0)}
    gun.mesh = g28
    gun.material_override = null
    gun.set_surface_override_material(0, null)
    gun.transform = gun.transform * g28_pose

func _restore_sniper(id):
    var r = snipers[id]
    snipers.erase(id)
    if is_instance_valid(r.gun) and r.gun.mesh == g28:
        r.gun.mesh = r.mesh
        r.gun.transform = r.pose
        r.gun.material_override = r.override
        r.gun.set_surface_override_material(0, r.surface)

func fit_body(s, id, rifle: bool):
    var body = s.get("_model")
    if rigs.has(id):
        var rig = rigs[id]
        var gun_ok = not rifle or (is_instance_valid(rig.gun) and rig.gun.mesh == weapon)
        if is_instance_valid(rig.model) and rig.model == body and rig.use_g36 == rifle and gun_ok:
            return
        _restore(id)
    if is_instance_valid(body) and body.name in [&"mc_1",&"mc_2",&"mc_3",&"mc_4",&"mc_5",&"mc_crew",&"Swat"]:
        _fit(body, id, body.name != &"Swat", rifle)

func _fit(model, id, west: bool, use_g36: bool):
    var body = model.find_child("Body" if west else "Soldier_body", true, false) as MeshInstance3D
    if not body or not body.mesh or body.material_override or body.mesh.get_surface_count() < 1:
        return
    var gun := _rifle(model) if use_g36 else null
    if not west and not _prepare_swat():
        return
    var jacket := _west_skin(body) if west else _skin(body, false)
    if not jacket:
        return
    var clothes = [[body, body.get_surface_override_material(0), jacket]]
    if not west:
        var head = model.find_child("Soldier_head", true, false) as MeshInstance3D
        if not head or not head.mesh or head.material_override or head.mesh.get_surface_count() < 1:
            return
        var helmet := _skin(head, true)
        if not helmet:
            return
        clothes.append([head, head.get_surface_override_material(0), helmet])
    var rig := {"model": model, "gun": gun, "use_g36": use_g36, "clothes": clothes}
    if gun:
        rig.mesh = gun.mesh
        rig.pose = gun.transform
        rig.override = gun.material_override
        rig.old_material = gun.get_surface_override_material(0)
        gun.mesh = weapon
        gun.material_override = null
        gun.set_surface_override_material(0, null)
        gun.transform = gun.transform * gun_pose
    rigs[id] = rig
    if gun and use_g36:
        var soldier = instance_from_id(id)
        if soldier is Soldier and not soldier.dead and soldier.cls and soldier.cls.kind==SoldierClass.Kind.RIFLEMAN:
            rifles[id] = {"gun":gun,"team":soldier.team,"voices":[],"sequence":0}
            _ensure_audio()
    for slot in clothes:
        slot[0].set_surface_override_material(0, slot[2])
    if not reported and api.has_method("log_info"):
        api.log_info("WEST Flecktarn camouflage active on " + str(model.name))
        reported = true

func _restore(id):
    var r = rigs[id]
    rigs.erase(id)
    _stop_shots(rifles, id)
    if is_instance_valid(r.gun) and r.gun.mesh == weapon:
        r.gun.mesh = r.mesh
        r.gun.material_override = r.override
        r.gun.transform = r.pose
        r.gun.set_surface_override_material(0, r.old_material)
    for slot in r.clothes:
        if is_instance_valid(slot[0]) and slot[0].get_surface_override_material(0) == slot[2]:
            slot[0].set_surface_override_material(0, slot[1])

# A dead Soldier can leave the roster while its original model is still on the
# field. Keep only the visuals and their undo data until the body goes away.
func keep_fallen(s, kind):
    var id = s.get_instance_id()
    var model = s.get("_model")
    if fallen.has(id):
        var saved = fallen[id]
        if s.team == saved.team and (not is_instance_valid(model) or model == saved.model):
            return
        release_fallen(id)
    if not rigs.has(id) or (is_instance_valid(model) and rigs[id].model != model):
        fit_body(s, id, kind == SoldierClass.Kind.RIFLEMAN)
    # The game can drop its live model reference before removing the mesh.
    if rigs.has(id):
        model = rigs[id].model
    if not gunners.has(id) and handheld_mg(s):
        _fit_mg3(s, id)
    _stop_shots(rifles, id)
    var mg = _stop_shots(gunners, id)
    var launchers := {}
    if kind == SoldierClass.Kind.ROCKET:
        _fit_pzf(s, launchers)
    fallen[id] = {"body":s, "team":s.team, "model":model, "mg":mg, "launchers":launchers}

func update_fallen(sides: Array, launchers: Dictionary):
    for id in fallen.keys():
        var entry = fallen[id]
        var s = entry.body
        if not is_instance_valid(s) or not s.is_inside_tree() or not s.dead or s.team != entry.team or s.team not in sides:
            release_fallen(id)
            continue
        var model = s.get("_model")
        if not is_instance_valid(entry.model) or not s.is_ancestor_of(entry.model) or (is_instance_valid(model) and model != entry.model):
            release_fallen(id)
        elif not entry.launchers.is_empty():
            launchers.merge(entry.launchers)

func release_fallen(id):
    var entry = fallen[id]
    fallen.erase(id)
    if rigs.has(id):_restore(id)
    if entry.mg:_restore_mg3_model(entry.mg)
    if snipers.has(id):_restore_sniper(id)
    for key in entry.launchers:
        if pzf_slots.has(key):_restore_pzf(key)
        if reserve_slots.has(key):_restore_reserve(key)

const T = CommandLayer.Tool
const INFANTRY_CARDS := [
    T.MEDEVAC, T.SQ_RIFLES, T.SQ_MG, T.SQ_AT, T.SQ_RECON, T.SQ_SAPPERS,
    T.SQ_MANPADS, T.SQ_MORTARS, T.SQ_SNIPERS, T.SQ_ATGM, T.SQ_SUPPORT, T.SQ_SF
]
var card_material: ShaderMaterial
var pictures := {}
var card_art

func card_icon(source):
    if not source or not api: return null
    if not card_art:
        var script = api.load_script("cards.gd")
        if not script: return null
        card_art = script.new()
        card_art.setup(api.mod_dir)
    return card_art.icon(source)

# The RTS HUD gives each picture its own material for hover and selection.
const HUD_PARAMS := ["pick", "lift", "px", "cut"]

func _hud_card(mat) -> bool:
    if not mat is ShaderMaterial or not mat.shader:
        return false
    var code: String = mat.shader.code
    return "uniform float pick" in code and "uniform float lift" in code and "uniform vec2 px" in code and "uniform float cut" in code

func _copy_hud_params(src, dst):
    for key in HUD_PARAMS:
        var value = src.get_shader_parameter(key)
        if value != null:
            dst.set_shader_parameter(key, value)

func _sync_picture(pic, state):
    if pic.texture!=state.icon:
        var old = state.icon
        state.stock = pic.texture
        state.icon = card_icon(pic.texture)
        if state.icon: pic.texture = state.icon
        state.applied.set_shader_parameter("baked",state.icon!=null)
        if old and state.tile.get("texture")==old:
            state.tile.texture = state.stock
    if state.icon and state.tile.get("texture")==state.stock:
        state.tile.texture = state.icon

func _restore_picture(pic,state):
    if not state.icon: return
    if is_instance_valid(pic) and pic.texture==state.icon:
        pic.texture = state.stock
    if is_instance_valid(state.tile) and state.tile.get("texture")==state.icon:
        state.tile.texture = state.stock

func _update_cards(grid):
    var current := {}
    if is_instance_valid(grid):
        for tile in grid.get_children():
            if tile.get("tool") not in INFANTRY_CARDS:
                continue
            var pic = tile.get("_image")
            if not pic is TextureRect:
                continue
            if pictures.has(pic) and pic.material == pictures[pic].applied:
                _sync_picture(pic,pictures[pic])
                current[pic] = pictures[pic]
                continue
            if pictures.has(pic):
                _restore_picture(pic,pictures[pic])
            if pic.material and not _hud_card(pic.material):
                continue
            if not card_material:
                if not west_map:
                    west_map = _texture("West.dxt1", 1024, 873840, 1280)
                var code := FileAccess.get_file_as_string(api.mod_dir.path_join("cards.gdshader"))
                if not west_map or code.is_empty():
                    return
                var shader_2d := Shader.new()
                shader_2d.code = code
                card_material = ShaderMaterial.new()
                card_material.shader = shader_2d
                card_material.set_shader_parameter("pattern", west_map)
            var original = pic.material
            var applied = card_material.duplicate()
            if original:
                applied.set_shader_parameter("hud", true)
                _copy_hud_params(original, applied)
            current[pic] = {"original":original, "applied":applied, "stock":null, "icon":null, "tile":tile}
            _sync_picture(pic,current[pic])
            pic.material = applied
    for pic in pictures:
        if not current.has(pic):
            _restore_picture(pic,pictures[pic])
        if is_instance_valid(pic) and not current.has(pic) and pic.material == pictures[pic].applied:
            var original = pictures[pic].original
            if original:
                _copy_hud_params(pic.material, original)
            pic.material = original
    pictures = current

func restore_all():
    _restore_audio()
    for id in fallen.keys():
        release_fallen(id)
    _update_cards(null)
    card_material = null
    card_art = null
    release_unused_launchers({})
    reserve_mesh = null
    pzf_meshes.clear()
    pzf_failed = false
    for id in gunners.keys():
        _restore_mg3(id)
    mg3 = null
    mg3_samples.clear()
    g36_samples.clear()
    g36_checked = false
    mg3_audio_checked = false
    mg3_failed = false
    for id in snipers.keys():
        _restore_sniper(id)
    g28 = null
    g28_failed = false
    for id in rigs.keys():
        _restore(id)
    skins.clear()
    weapon = null
    shader = null
    west_map = null
    west_shader = null
    reported = false
    fabric = null

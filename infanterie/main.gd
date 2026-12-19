extends Node

# Cosmetic only. Keep the existing weapon node, visibility, skeleton and gameplay.
var gun_pose := Transform3D(Basis(Vector3.UP, .24) * Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(.003, .071, .097))
var api
var rigs := {}
var cooldown := 0.0
var failed := false
var weapon: Mesh
var g28: Mesh
var g28_failed := false
var snipers := {}
var mg3: Mesh
var mg3_failed := false
var gunners := {}
var mg3_samples: Array[AudioStreamWAV] = []
var mg3_audio_checked := false
# The stock sniper mesh points along +Z. Keep the grip at the hand pivot.
var g28_pose := Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT).scaled(Vector3.ONE * .057), Vector3(0, -.011, 0))
var fabric: Texture2D
var shader: Shader
var west_shader: Shader
var west_map: Texture2D
var skins := {}
var reported := false

func _mod_init(mod_api):
    api = mod_api
    api.register_setting("panzergrenadier", {
        "type": "bool", "default": true,
        "label": "WEST-Flecktarn, G36, G28 und MG3",
        "description": "Flecktarn für alle WEST-Rollen. Alle 14 WEST-Rollen mit M4 erhalten das G36, Sniper das G28 und LMG-Schützen das dunkle MG3 mit acht Schussvarianten. Multiplayer experimentell.",
        "callback": toggle
    })
    toggle(bool(api.get_setting("panzergrenadier", true)))

func toggle(enabled: bool):
    set_process(enabled)
    cooldown = 0.0
    failed = false
    if not enabled:
        restore_all()

func _mod_unload():
    toggle(false)
    api = null

func _exit_tree():
    restore_all()

func _texture(path: String, width: int, expected: int, height := 1024) -> ImageTexture:
    var data := FileAccess.get_file_as_bytes(api.mod_dir.path_join(path))
    if data.size() != expected:
        return null
    var image := Image.create_from_data(width, height, true, Image.FORMAT_DXT1, data)
    return ImageTexture.create_from_image(image)

func _prepare(source: BaseMaterial3D) -> bool:
    var atlas := _texture("G36.dxt1", 1536, 1048592)
    fabric = _texture("Flecktarn.dxt1", 1024, 699064)
    var code := FileAccess.get_file_as_string(api.mod_dir.path_join("uniform.gdshader"))
    if not atlas or not fabric or code.is_empty():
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
    shader = Shader.new()
    shader.code = code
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
        api.log_warn("G36 oder Swat-Uniform fehlt. Originalwaffen bleiben erhalten.")
        return null
    return gun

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
        api.log_warn("MG3 fehlt oder ist inkompatibel. Original-MG bleibt erhalten.")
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

func _ensure_audio():
    if gunners.is_empty():
        return
    if not mg3_audio_checked:
        mg3_audio_checked = true
        for i in range(1, 9):
            var sample := api.load_audio("sounds/MG3-B-%d.wav" % i) as AudioStreamWAV
            if sample:
                sample.loop_mode = AudioStreamWAV.LOOP_DISABLED
                mg3_samples.append(sample)
        if mg3_samples.is_empty():
            api.log_warn("MG3-Sounds fehlen. Originalton bleibt aktiv.")
    if mg3_samples.is_empty():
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
    mg3_router.bw_callback = _mg3_shot
    output.gunfire = mg3_router

func _mg3_shot(s, origin: Vector3) -> bool:
    var r = gunners.get(s.get_instance_id())
    if not r or s.dead or s.team != 0 or not s.cls or s.cls.kind != SoldierClass.Kind.LMG or is_instance_valid(s.get("on_gun")):
        return false
    if not is_instance_valid(r.gun) or r.gun.mesh != mg3 or mg3_samples.is_empty():
        return false
    if not mg3_output.enabled:
        return true
    var speaker: AudioStreamPlayer3D
    for voice in r.voices:
        if not voice.playing:
            speaker = voice
            break
    if not speaker:
        if r.voices.size() >= 9:
            speaker = r.voices.pop_front()
            speaker.stop()
        else:
            speaker = AudioStreamPlayer3D.new()
            speaker.bus = MenuMusic.sfx_bus()
            speaker.unit_size = 34.0
            speaker.max_distance = 420.0
            speaker.max_db = -9.33
            speaker.volume_db = speaker.max_db
            add_child(speaker)
        r.voices.append(speaker)
    speaker.global_position = origin
    speaker.stream = mg3_samples[r.sequence]
    r.sequence = (r.sequence + 1) % mg3_samples.size()
    speaker.play()
    return true

func _fit_mg3(s, id):
    if gunners.has(id):
        var current = gunners[id].gun
        if is_instance_valid(current) and current.mesh == mg3 and s.is_ancestor_of(current):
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
    gunners[id] = {"gun": gun, "mesh": gun.mesh, "pose": gun.transform, "hidden": hidden,
        "override": gun.material_override, "surface": gun.get_surface_override_material(0)}
    for slot in hidden:
        slot[0].layers = 0
    gun.mesh = mg3
    gun.material_override = null
    gun.set_surface_override_material(0, null)
    gun.transform = gun.transform * MG3_POSE
    gunners[id].voices = []
    gunners[id].sequence = 0

func _restore_mg3(id):
    var r = gunners[id]
    gunners.erase(id)
    for voice in r.voices:
        voice.stop()
        voice.queue_free()
    for slot in r.hidden:
        if is_instance_valid(slot[0]) and slot[0].layers == 0:
            slot[0].layers = slot[1]
    if is_instance_valid(r.gun) and r.gun.mesh == mg3:
        r.gun.mesh = r.mesh
        r.gun.transform = r.pose
        r.gun.material_override = r.override
        r.gun.set_surface_override_material(0, r.surface)

func _sniper_gun(s) -> MeshInstance3D:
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
            api.log_warn("G28 fehlt oder ist inkompatibel. Sniper behalten das Originalgewehr.")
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

func _fit(model, id, west: bool, use_g36: bool):
    var body = model.find_child("Body" if west else "Soldier_body", true, false) as MeshInstance3D
    if not body or not body.mesh or body.material_override or body.mesh.get_surface_count() < 1:
        return
    var gun := _rifle(model) if use_g36 else null
    if not west and not gun:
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
    for slot in clothes:
        slot[0].set_surface_override_material(0, slot[2])
    if not reported and api.has_method("log_info"):
        api.log_info("WEST-Flecktarn aktiv: " + str(model.name))
        reported = true

func _restore(id):
    var r = rigs[id]
    rigs.erase(id)
    if is_instance_valid(r.gun) and r.gun.mesh == weapon:
        r.gun.mesh = r.mesh
        r.gun.material_override = r.override
        r.gun.transform = r.pose
        r.gun.set_surface_override_material(0, r.old_material)
    for slot in r.clothes:
        if is_instance_valid(slot[0]) and slot[0].get_surface_override_material(0) == slot[2]:
            slot[0].set_surface_override_material(0, slot[1])

const T = CommandLayer.Tool
const INFANTRY_CARDS := [
    T.MEDEVAC, T.SQ_RIFLES, T.SQ_MG, T.SQ_AT, T.SQ_RECON, T.SQ_SAPPERS,
    T.SQ_MANPADS, T.SQ_MORTARS, T.SQ_SNIPERS, T.SQ_ATGM, T.SQ_SUPPORT, T.SQ_SF
]
var card_material: ShaderMaterial
var pictures := {}

func _update_cards(grid):
    var current := {}
    if is_instance_valid(grid):
        for tile in grid.get_children():
            if tile.get("tool") not in INFANTRY_CARDS:
                continue
            var pic = tile.get("_image")
            if not pic is TextureRect or (pic.material and pic.material != card_material):
                continue
            if not card_material:
                if not west_map:
                    west_map = _texture("West.dxt1", 1024, 873840, 1280)
                var code := FileAccess.get_file_as_string(api.mod_dir.path_join("karten.gdshader"))
                if not west_map or code.is_empty():
                    return
                var shader_2d := Shader.new()
                shader_2d.code = code
                card_material = ShaderMaterial.new()
                card_material.shader = shader_2d
                card_material.set_shader_parameter("pattern", west_map)
            if pic.material != card_material:
                pic.material = card_material
            current[pic] = true
    for pic in pictures:
        if is_instance_valid(pic) and not current.has(pic) and pic.material == card_material:
            pic.material = null
    pictures = current

func restore_all():
    _restore_audio()
    for id in gunners.keys():
        _restore_mg3(id)
    mg3 = null
    mg3_samples.clear()
    mg3_audio_checked = false
    mg3_failed = false
    _update_cards(null)
    card_material = null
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

func _process(delta):
    if not is_processing():
        return
    var in_match = api.is_in_match()
    var game = api.get_game() if in_match else null
    var cmd = game.get("command") if is_instance_valid(game) else null
    var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) and cmd.team >= 0 and Game.faction_of(cmd.team) == Faction.Kind.BLUE else null
    _update_cards(bar.get("_grid") if is_instance_valid(bar) else null)
    cooldown -= delta
    if cooldown > 0.0:
        return
    cooldown = .5
    if not in_match:
        if weapon or west_map or g28 or g28_failed or mg3 or mg3_failed or not rigs.is_empty():
            restore_all()
        return
    var active := {}
    var active_snipers := {}
    var active_gunners := {}
    for s in api.get_soldiers():
        if not is_instance_valid(s) or not s.is_inside_tree() or s.dead or s.team != 0:
            continue
        if not s.cls:
            continue
        var id = s.get_instance_id()
        if s.cls.kind == SoldierClass.Kind.LMG:
            active_gunners[id] = true
            _fit_mg3(s, id)
        if s.cls.kind == SoldierClass.Kind.SNIPER:
            active_snipers[id] = true
            _fit_sniper(s, id)
        var model = s.get("_model")
        if not is_instance_valid(model):
            continue
        var west = model.name in [&"mc_1", &"mc_2", &"mc_3", &"mc_4", &"mc_5", &"mc_crew"]
        if not west and (s.cls.kind != SoldierClass.Kind.RIFLEMAN or model.name != &"Swat"):
            continue
        var use_g36: bool = s.cls.kind not in [
            SoldierClass.Kind.LMG, SoldierClass.Kind.MARKSMAN,
            SoldierClass.Kind.SNIPER, SoldierClass.Kind.SPOTTER
        ]
        active[id] = true
        if rigs.has(id):
            var r = rigs[id]
            if r.model == model and r.use_g36 == use_g36 and (r.gun == null or (is_instance_valid(r.gun) and r.gun.mesh == weapon and r.gun.is_inside_tree())):
                continue
            _restore(id)
        _fit(model, id, west, use_g36)
    for id in gunners.keys():
        if not active_gunners.has(id):
            _restore_mg3(id)
    _ensure_audio()
    for id in snipers.keys():
        if not active_snipers.has(id):
            _restore_sniper(id)
    for id in rigs.keys():
        if not active.has(id):
            _restore(id)

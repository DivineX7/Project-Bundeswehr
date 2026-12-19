extends Node

const TITLE = "Patria"
var api
var bridge
var audio_adapter
var wheels
var models := []
var icon
var rigs := {}
var cards := {}
var selected
var native_vm := {}
var timer := 0.0
var tool_id := -1

# UnitRoster reads UnitFigures directly. UnitMarks also bakes a texture atlas.
var side_mark: Texture2D
var mark_owner
var mark_original: Texture2D
var mark_key := ""
var mark_cache: Dictionary = {}

func _invalidate_marks(node):
    if is_instance_valid(node):
        node.set("_baked_for",0.0)
        if node is CanvasItem: node.queue_redraw()

func _update_mark(cmd):
    var marks = cmd.get("_unit_marks") if is_instance_valid(cmd) else null
    if not is_instance_valid(marks) or not side_mark:
        if mark_original and mark_cache.get(mark_key)==side_mark:
            mark_cache[mark_key] = mark_original
            _invalidate_marks(mark_owner)
        mark_owner = null
        mark_original = null
        mark_cache = {}
        return
    var cache = bridge.figures()
    if not cache is Dictionary: return
    if mark_owner == marks and cache.get(mark_key)==side_mark: return
    var original = bridge.stryker_mark()
    if not original: return
    if original != side_mark:
        var key = bridge.mark_key()
        if cache.get(key) != original: return
        mark_original = original
        mark_cache = cache
        mark_key = key
        cache[key] = side_mark
    mark_owner = marks
    _invalidate_marks(marks)
    api.log_info("Patria HUD mark %s active=%s" % [mark_key,bridge.stryker_mark()==side_mark])

func _mod_init(a):
    api = a
    process_priority = 1015
    set_process(false)
    var game_script = api.load_script("game.gd")
    wheels = api.load_script("wheels.gd")
    if not game_script or not wheels:
        api.log_warn("Patria scripts unavailable")
        return
    bridge = game_script.new()
    var sound_script = api.load_script("sound.gd")
    if sound_script: audio_adapter = sound_script.new()
    tool_id = bridge.tool()
    _load_shots()
    var image := Image.load_from_file(api.mod_dir.path_join("Patria.png"))
    if not image or image.is_empty(): return
    image.generate_mipmaps()
    icon = ImageTexture.create_from_image(image)
    var side := Image.load_from_file(api.mod_dir.path_join("Patria-Side.png"))
    if side and not side.is_empty():
        side.generate_mipmaps()
        side_mark = ImageTexture.create_from_image(side)
    for i in 3:
        var scene = api.load_gltf("Patria-LOD%d.glb" % i)
        var hull = scene.find_child("Hull",true,false) if scene else null
        if scene and scene.name == "Hull": hull = scene
        if not hull or not hull.has_node("Turret/Gun/Muzzle") or not hull.has_node("Ramp"):
            if scene: scene.free()
            api.log_warn("Missing Patria LOD %d" % i)
            return
        if hull != scene:
            hull.get_parent().remove_child(hull)
            scene.free()
        models.append(hull)
    set_process(true)
    if api.has_method("on"): api.on("vehicle_spawned",_spawned)
    api.log_info("Patria 6x6 ready for WEST Stryker")

func _eligible(v):
    return is_instance_valid(v) and v is Node3D and v.is_inside_tree() and not v.get("dead") and bridge.matches(v)

func _spawned(v):
    if api and _eligible(v): _spawn_ready.call_deferred(v)

func _spawn_ready(v):
    if api and _eligible(v) and not rigs.has(v.get_instance_id()) and not api.is_online_mp() and api.is_in_match():
        _attach(v)

func _attach(v):
    var stock = v.get_node_or_null("Model")
    if not stock or (not stock is GeometryInstance3D and stock.find_children("*","MeshInstance3D",true,false).is_empty() and stock.find_children("*","MultiMeshInstance3D",true,false).is_empty()):
        stock = v
    var body = stock.get_node_or_null("Sprung")
    if not body: body = stock
    var hidden := {}
    var nodes = stock.find_children("*","GeometryInstance3D",true,false)
    if stock is GeometryInstance3D: nodes.append(stock)
    if v.get("_mark_plates") is Array: nodes.append_array(v._mark_plates)
    for m in nodes:
        if not is_instance_valid(m) or not (m is MeshInstance3D or m is MultiMeshInstance3D): continue
        var path = str(v.get_path_to(m)).to_lower()
        if "bundeswehrpatria" in path or "crates/" in path or "passenger" in path or "effect" in path or "muzzleflash" in path: continue
        if m.layers: hidden[m] = m.layers
    if hidden.is_empty(): return
    var art = models[0].duplicate()
    art.name = "BundeswehrPatria"
    var wheel_set = wheels.batch(art)
    body.add_child(art)
    for m in hidden: m.layers = 0
    var yaw = v.get("_mg") as Node3D
    if not yaw: yaw = body.find_child("Turret",true,false) as Node3D
    if yaw and art.is_ancestor_of(yaw): yaw = null
    var barrel = v.get("_mg_barrel") as Node3D
    if not barrel and yaw: barrel = yaw.get_node_or_null("Gun")
    var muzzle = v.get("_mg_muzzle") as Node3D
    if not muzzle and yaw: muzzle = yaw.find_child("Muzzle",true,false) as Node3D
    var r = {"v":v,"art":art,"hidden":hidden,"wheels":wheel_set,"pose":v.global_transform,
        "turret":art.get_node("Turret"),"gun":art.get_node("Turret/Gun"),"tip":art.get_node("Turret/Gun/Muzzle"),
        "yaw":yaw,"barrel":barrel,"muzzle":muzzle,"original":muzzle.position if muzzle else null,
        "ramp":art.get_node("Ramp"),"hold":0.0,"count":-1,"roll":0.0,"steer":0.0,"lod":0}
    r.voices = []
    r.sequence = 0
    v.set_meta(&"_bw_patria_title", TITLE)
    v.set_meta(&"_bw_patria_hmg", _play_shot.bind(v.get_instance_id()))
    r.sound_logged = false
    r.sound_delay = 0.6
    rigs[v.get_instance_id()] = r
    _detail(r)
    api.log_info("Patria active: %s, meshes=%d, turret=%s barrel=%s muzzle=%s" % [v.get_path_to(body),hidden.size(),yaw!=null,barrel!=null,muzzle!=null])

# The hull schedules shots. Direct control reads the same interval and gap.
const MG_INTERVAL := 60.0 / 600.0
const MG_GAP := [0.45, 0.95]

func _sync_timing(r):
    var v = r.v
    var gun = v.get("apc_gun")
    if not is_instance_valid(gun) or not gun.get("spec") is Dictionary or gun.spec.is_empty(): return
    if not v.get("_mg_iv") is float or not v.get("_mg_gap_t") is Array: return
    if not r.has("timing"):
        r.timing = {"interval": v._mg_iv, "gap": v._mg_gap_t}
    var old = r.timing
    if not is_equal_approx(v._mg_iv, MG_INTERVAL):
        old.interval = v._mg_iv
        v._mg_iv = MG_INTERVAL
    if v._mg_gap_t != MG_GAP:
        old.gap = v._mg_gap_t
        var gap = old.gap.duplicate()
        gap.assign(MG_GAP)
        v._mg_gap_t = gap
    # Never edit a shared APC preset in place.
    if not is_same(gun.spec, old.get("local_spec")):
        old.spec = gun.spec
        old.local_spec = gun.spec.duplicate()
        old.local_spec.interval = MG_INTERVAL
        old.local_spec.gap = v._mg_gap_t.duplicate()
        gun.spec = old.local_spec
        api.log_info("Patria MG interval=%s s, burst gap=%s s" % [v._mg_iv,v._mg_gap_t])

func _restore_timing(r):
    if not r.has("timing"): return
    var v = r.v
    var old = r.timing
    if v.get("_mg_iv") is float and is_equal_approx(v._mg_iv, MG_INTERVAL):
        v._mg_iv = old.interval
    if v.get("_mg_gap_t") == MG_GAP: v._mg_gap_t = old.gap
    var gun = v.get("apc_gun")
    if is_instance_valid(gun) and is_same(gun.get("spec"),old.local_spec):
        gun.spec = old.spec

func _detail(r):
    _sync_timing(r)
    var cam = r.v.get_viewport().get_camera_3d()
    if not cam: return
    var distance = cam.global_position.distance_to(r.v.global_position)
    if cam.projection == Camera3D.PROJECTION_ORTHOGONAL: distance = cam.size
    var lod = 0 if distance < (32 if r.lod==0 else 28) else (1 if distance < (85 if r.lod<2 else 78) else 2)
    if r.lod == lod: return
    var model = models[lod]
    r.art.mesh = model.mesh
    for path in ["Ramp","Turret","Turret/Gun"]:
        r.art.get_node(path).mesh = model.get_node(path).mesh
    r.wheels.multimesh.mesh = model.get_node("WheelR1").mesh
    r.lod = lod

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    if is_instance_valid(r.v):
        _restore_timing(r)
        if audio_adapter and r.get("native",false): audio_adapter.detach(r.v)
        for key in [&"_bw_patria_title", &"_bw_entry", &"_bw_patria_hmg", &"_bw_patria_hmg_fired"]:
            if r.v.has_meta(key): r.v.remove_meta(key)
    for m in r.hidden:
        if is_instance_valid(m) and m.layers==0: m.layers = r.hidden[m]
    if is_instance_valid(r.muzzle): r.muzzle.position = r.original
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

var shots: Array[AudioStream] = []

func _load_shots():
    for index in [2,1,3,4]:
        var path = "res://Assets/Audio/gunfire/50_25_hills_42_shot%02d.wav" % index
        if ResourceLoader.exists(path):
            var sample = ResourceLoader.load(path) as AudioStream
            if sample: shots.append(sample)
    api.log_info("Patria .50 samples loaded: %d" % shots.size())

func _play_shot(db: float, id: int) -> bool:
    if shots.is_empty() or not rigs.has(id): return false
    var r = rigs[id]
    if not is_instance_valid(r.tip) or not r.tip.is_inside_tree(): return false
    var pool: Array = r.voices
    var speaker: AudioStreamPlayer3D
    if pool.size() < 8:
        speaker = AudioStreamPlayer3D.new()
        speaker.bus = bridge.effects_bus()
        speaker.unit_size = 34.0
        speaker.max_distance = 420.0
        speaker.max_db = -5.0
        r.art.add_child(speaker)
        speaker.top_level = true
    else:
        speaker = pool.pop_front()
        speaker.stop()
    pool.append(speaker)
    speaker.global_position = r.tip.global_position
    speaker.stream = shots[r.sequence % shots.size()]
    speaker.volume_db = -5.0 + db
    speaker.pitch_scale = [1.12,1.08,1.15,1.10,1.13][r.sequence % 5]
    speaker.play()
    if r.sequence == 0:
        api.log_info("Patria muzzle audio requested: %s" % speaker.stream.resource_path)
    r.sequence += 1
    return true

func _animate(r,dt):
    if r.sound_delay>0:
        r.sound_delay -= dt
        if r.sound_delay<=0 and audio_adapter:
            r.native = audio_adapter.attach(r.v)
            api.log_info("Patria audio: native=%s ctd=%s" % [r.native,r.v.has_method("ctd_is_stunned")])
    if not r.sound_logged and r.sequence>0:
        for speaker in r.voices:
            if speaker.playing and speaker.get_playback_position()>0:
                api.log_info("Patria muzzle playing: %s" % speaker.stream.resource_path)
                r.sound_logged = true
                break
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2:
        travel = 0
        turn = 0
    if absf(travel)>.0001 or r.steer!=0:
        var steer := clampf(atan(turn*4.14/travel),-.55,.55) if absf(travel)>.0001 else 0.0
        r.steer = move_toward(r.steer,steer,dt*3)
        r.roll = wrapf(r.roll-travel/.692,-PI,PI)
        wheels.pose(r.wheels,r.roll,r.steer)
    if is_instance_valid(r.yaw): r.turret.rotation.y = r.yaw.rotation.y
    elif r.v.get("_mg_yaw") is float: r.turret.rotation.y = r.v._mg_yaw
    if is_instance_valid(r.barrel): r.gun.rotation.x = r.barrel.rotation.x
    if is_instance_valid(r.muzzle) and r.muzzle.is_inside_tree():
        if not r.muzzle.global_position.is_equal_approx(r.tip.global_position):
            r.muzzle.global_position = r.tip.global_position
    var bay = r.v.get("bay")
    r.hold = maxf(0,r.hold-dt)
    if is_instance_valid(bay):
        var count = bay.aboard() if bay.has_method("aboard") else -1
        var moving = bay.get("_moving")
        if bay.get("dismounting") or ((moving is Array or moving is Dictionary) and not moving.is_empty()) or (r.count>=0 and count!=r.count):
            r.hold = 1.5
        r.count = count
    if absf(travel)>maxf(.01,dt*.65): r.hold = 0
    r.ramp.rotation.x = move_toward(r.ramp.rotation.x,2.2 if r.hold>0 else 0.0,dt*3)

func _patch(row,current):
    if not row is Array: return
    for c in row:
        if not is_instance_valid(c) or not c is Control: continue
        var tile = c.get("card")
        var menu := tile is Dictionary
        if menu:
            if tile.get("tool")!=tool_id or not tile.get("vehicle") or not is_instance_valid(c.get("_pic")): continue
        elif c.get("tool")!=tool_id or not c.get("label") is String or not "texture" in c:
            continue
        current[c] = true
        if not cards.has(c):
            if menu:
                cards[c] = [true,tile,c.tex,c._pic.tex,c.tooltip_text]
                c.card = tile.duplicate()
            else:
                cards[c] = [false,c.label,c.texture,c._image.texture if c.get("_image") is TextureRect else null,c.tooltip_text]
        if menu:
            if c.card.name==TITLE.to_upper() and c.tex==icon: continue
            c.card.name = TITLE.to_upper()
            c.tex = icon
            c._pic.tex = icon
            c._pic.queue_redraw()
        else:
            if c.label==TITLE.to_upper() and c.texture==icon: continue
            c.label = TITLE.to_upper()
            c.texture = icon
            if c.get("_image") is TextureRect: c._image.texture = icon
            if c.get("_face") is CanvasItem: c._face.queue_redraw()
        c.tooltip_text = TITLE+"\nArmoured personnel carrier"
        c.queue_redraw()

func _release(current):
    for c in cards.keys():
        if current.has(c): continue
        var old = cards[c]
        cards.erase(c)
        if not is_instance_valid(c): continue
        if old[0]:
            if not c.get("card") is Dictionary or c.card.get("tool")!=tool_id: continue
            c.card = old[1]
            c.tex = old[2]
            if is_instance_valid(c.get("_pic")):
                c._pic.tex = old[3]
                c._pic.queue_redraw()
        else:
            if c.get("tool")!=tool_id: continue
            c.label = old[1]
            c.texture = old[2]
            if c.get("_image") is TextureRect: c._image.texture = old[3]
            if c.get("_face") is CanvasItem: c._face.queue_redraw()
        c.tooltip_text = old[4]
        c.queue_redraw()

func _scan(game,cmd,offline):
    var current := {}
    var live := {}
    if is_instance_valid(game):
        for v in api.get_vehicles():
            if not _eligible(v): continue
            var id = v.get_instance_id()
            live[id] = true
            if not rigs.has(id): _attach(v)
            elif is_instance_valid(rigs[id].art): _detail(rigs[id])
        var sb = game.get("sandbox")
        var tray = sb.get("_tray") if is_instance_valid(sb) else null
        if is_instance_valid(tray) and tray.get("_faction")==0: _patch(tray.get("_cards"),current)
        var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
        if is_instance_valid(bar) and bar.get("_grid") is Node: _patch(bar._grid.get_children(),current)
    elif offline:
        var menu = get_tree().root.get_node_or_null("Main/TesterMenu")
        var picker = menu.find_child("AutoBattler",true,false) if is_instance_valid(menu) else null
        if is_instance_valid(picker) and picker.is_visible_in_tree() and not picker.get("lobby_mode") and not picker.get("_net_role") and is_instance_valid(picker.get("battle")):
            var rows = picker.get("_cards")
            var factions = picker.battle.get("factions")
            if rows is Array and factions is Array:
                for i in mini(rows.size(),factions.size()):
                    if factions[i]==0: _patch(rows[i],current)
    _release(current)
    _bind_rts_cache(cmd)
    for id in rigs.keys():
        if not live.has(id): _remove(id)

func _clear_card():
    if is_instance_valid(selected) and selected.get("vm") is Dictionary and selected.vm.has("_bw_patria"):
        selected.show_hull(native_vm)
    selected = null
    native_vm = {}

func _hud(cmd):
    var d = cmd.get("_dossier") if is_instance_valid(cmd) else null
    var c = d.get("_hull_card") if is_instance_valid(d) else null
    if not is_instance_valid(c) or not c.is_visible_in_tree() or not d.get("_hulls") is Array or d._hulls.size()!=1 or not is_instance_valid(d._hulls[0]) or not rigs.has(d._hulls[0].get_instance_id()):
        _clear_card()
        return
    if selected!=c: _clear_card()
    if not c.get("vm") is Dictionary or c.vm.is_empty() or c.vm.has("_bw_patria"): return
    selected = c
    native_vm = c.vm
    var vm = native_vm.duplicate()
    vm._bw_patria = true
    vm.name = TITLE
    if icon: vm.photo = icon
    c.show_hull(vm)

# RtsSidebar._texture_for(tool) supplies the next update_view and rebuilt tiles.
var _rts_cache
var _rts_originals := {}

func _bind_rts_cache(cmd):
    var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
    var cache = bar.get("_texture_cache") if is_instance_valid(bar) else null
    if not is_same(cache, _rts_cache):
        for tool in _rts_originals:
            if _rts_cache.get(tool) == icon:
                _rts_cache[tool] = _rts_originals[tool]
        _rts_originals.clear()
        _rts_cache = cache

# The RTS sidebar refreshes its picture independently of the card label.
# Check only tracked tiles after the HUD update, between full vehicle scans.
func _sync_rts_icons():
    if not icon: return
    for c in cards:
        if not is_instance_valid(c) or cards[c][0] or c.get("tool") != tool_id: continue
        if _rts_cache is Dictionary and c.tool is int and c.tool >= 0:
            var stock = _rts_cache.get(c.tool)
            if stock is Texture2D and stock != icon:
                _rts_originals[c.tool] = stock
                _rts_cache[c.tool] = icon
            # A newly built tile can already contain our icon. Keep undo clean.
            if _rts_originals.has(c.tool):
                var saved = cards[c]
                if saved[2] == icon: saved[2] = _rts_originals[c.tool]
                if saved[3] == icon: saved[3] = _rts_originals[c.tool]
        if not c.is_visible_in_tree(): continue
        var pic = c.get("_image")
        # update_view can reset just the name while the cached icon stays correct.
        var rename = c.label != TITLE.to_upper()
        var repaint = c.texture != icon or (pic is TextureRect and pic.texture != icon)
        if not rename and not repaint: continue
        if rename: c.label = TITLE.to_upper()
        if repaint:
            c.texture = icon
            if pic is TextureRect: pic.texture = icon
        if c.get("_face") is CanvasItem: c._face.queue_redraw()
        c.queue_redraw()

func _process(dt):
    if not api: return
    var offline = not api.is_online_mp()
    var game = api.get_game() if offline and api.is_in_match() else null
    var cmd = game.get("command") if is_instance_valid(game) else null
    timer -= dt
    if timer<=0 or (not offline and (not rigs.is_empty() or not cards.is_empty())):
        timer = .20
        _scan(game,cmd,offline)
        _update_mark(cmd)
    if is_instance_valid(cmd): _sync_rts_icons()
    for id in rigs.keys():
        var r = rigs[id]
        if not game or not is_instance_valid(r.v) or not r.v.is_inside_tree() or not is_instance_valid(r.art) or r.v.get("dead"):
            _remove(id)
        else:
            _animate(r,dt)
    _hud(cmd)

func _mod_unload():
    _bind_rts_cache(null)
    set_process(false)
    _update_mark(null)
    _clear_card()
    _release({})
    for id in rigs.keys(): _remove(id)
    for model in models:
        if is_instance_valid(model): model.free()
    models.clear()
    shots.clear()
    api = null

func _exit_tree():
    _mod_unload()

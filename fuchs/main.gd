extends Node

const TITLE = "TPz Fuchs"
const SIZE = 0.87
var api
var template
var icon
var portrait
var ammo_icon
var ammo_portrait
var figures
var mark
var marks
var originals := {}
var figure_cache
var logged := false
var rigs := {}
var cards := {}
var selected
var native_vm := {}
var timer := 0.0
var tool_id := 14
var ammo_tool := -1
var kinds := {}

func _pictures(file):
    var image := Image.load_from_file(api.mod_dir.path_join(file))
    if image and not image.is_empty():
        # Small cards overlay a count at top left and the label at the bottom.
        # Reserve space for both without changing the full dossier portrait.
        var framed := Image.create(800,480,false,Image.FORMAT_RGBA8)
        image.convert(Image.FORMAT_RGBA8)
        framed.blit_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i(124,48))
        framed.generate_mipmaps()

        image.generate_mipmaps()
        return [ImageTexture.create_from_image(framed),ImageTexture.create_from_image(image)]
    return [null,null]

func _icon_for(tool):
    return ammo_icon if tool == ammo_tool else icon

func _mod_init(a):
    api = a
    process_priority = 1010
    if api.has_method("on"): api.on("vehicle_spawned",_spawned)
    var standard = _pictures("Fuchs.png")
    icon = standard[0]
    portrait = standard[1]
    var ammo = _pictures("FuchsAmmo.png")
    ammo_icon = ammo[0] if ammo[0] else icon
    ammo_portrait = ammo[1] if ammo[1] else portrait
    var profile := Image.load_from_file(api.mod_dir.path_join("FuchsMark.png"))
    if api.has_method("load_script"):
        var bridge = api.load_script("figures.gd")
        if bridge:
            figures = bridge.new()
            ammo_tool = figures.ammo_tool()
    if profile and not profile.is_empty():
        profile.generate_mipmaps()
        mark = ImageTexture.create_from_image(profile)
    template = api.load_gltf("Fuchs.glb")
    if not template or not template.find_child("DoorR",true,false):
        api.log_warn("TPz Fuchs model unavailable")
        set_process(false)

func _apc(v):
    var script = v.get_script()
    if not kinds.has(script):
        var base = script
        kinds[script] = -1
        while base:
            var values = base.get_script_constant_map().get("Kind",{})
            if values.has("APC"):
                kinds[script] = values.APC
                break
            base = base.get_base_script()
    return kinds[script] >= 0 and v.get("kind")==kinds[script]

func _eligible(v):
    return _apc(v) or (figures and figures.ammo(v))

func _spawned(v):
    if api and is_instance_valid(v) and v is Node3D and _eligible(v):
        _spawn_ready.call_deferred(v)

func _spawn_ready(v):
    if api and is_instance_valid(v) and v.is_inside_tree() and not v.get("dead") and not rigs.has(v.get_instance_id()) and not api.is_online_mp() and api.is_in_match() and _eligible(v):
        _attach(v)

func _attach(v):
    var model = v.get_node_or_null("Model")
    var ammo = not _apc(v)
    var body = model if ammo else v.get_node_or_null("Model/Sprung")
    if not body or (not ammo and not body.has_node("Hull")):
        return
    var art = template.duplicate()
    var parts := {}
    for part in art.find_children("*","Node3D",true,false):
        parts[part.name] = part
    var wheels := []
    for i in range(1,7):
        var axle = parts.get("Axle"+str(i))
        var roll = parts.get("Roll"+str(i))
        if not axle or not roll:
            art.free()
            return
        wheels.append([axle,roll,axle.position.x*SIZE, [1.0,0.51,0.0][(i-1)/2]])
    for key in ["DoorL","DoorR"]:
        if not parts.has(key):
            art.free()
            return
    var hidden := {}
    for m in model.find_children("*","MeshInstance3D",true,false):
        if m.layers:
            hidden[m] = m.layers
    if not ammo:
        for m in v.get_children():
            if m is MeshInstance3D and m.mesh and m.get_aabb().size.is_equal_approx(Vector3(.04,.15,.62)):
                hidden[m] = m.layers
    art.name = "BundeswehrFuchs"
    art.scale = Vector3.ONE*SIZE
    body.add_child(art)
    for m in hidden:
        m.layers = 0
    rigs[v.get_instance_id()] = {"v":v,"art":art,"ammo":ammo,
        "parts":parts,"hidden":hidden,"wheels":wheels,
        "pose":v.global_transform,"hold":0.0,"count":-1,"open":0.0,"transfer":null,"ramp":body.get_node_or_null("Ramp")}
    api.log_info("TPz Fuchs visual replacement active on %s %s" % ["Ammo Truck" if ammo else "Utility Vehicle",v.get_instance_id()])

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    for m in r.hidden:
        if is_instance_valid(m):
            m.layers = r.hidden[m]
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

# Utility jobs store casualties and prisoners separately from bay.aboard().
# Observe transitions only. A parked, loaded vehicle should still close.
func _size_of(items) -> int:
    return items.size() if items is Array or items is Dictionary else 0

func _utility_doors(r):
    var u = r.v.get("utility")
    if not is_instance_valid(u):
        r.transfer = null
        return
    var bearer = u.get("bearer")
    var helper := is_instance_valid(bearer)
    var incoming = u.get("coming")
    var state := Vector4i(_size_of(u.get("wounded")), _size_of(u.get("prisoners")),
        int(helper), _size_of(incoming))
    if r.transfer != null and r.transfer != state:
        r.hold = 1.8
        api.log_info("Fuchs %s transfer: wounded=%d prisoners=%d helper=%d incoming=%d" %
            [r.v.get_instance_id(),state.x,state.y,state.z,state.w])
    r.transfer = state
    if helper or state.w > 0:
        r.hold = maxf(r.hold,0.8)

func _animate(r,dt:float):
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2:
        travel = 0
        turn = 0
    var steer := clampf(atan(turn*3.55/travel),-.55,.55) if absf(travel)>.0001 else 0.0
    for w in r.wheels:
        w[0].rotation.y = move_toward(w[0].rotation.y,steer*w[3],dt*3.0)
        w[1].rotate_x(-(travel+turn*w[2])/(.60*SIZE))
    if r.ammo: return
    var p = r.parts
    var bay = r.v.get("bay")
    r.hold = maxf(0,r.hold-dt)
    if is_instance_valid(bay):
        var count = bay.aboard() if bay.has_method("aboard") else -1
        var moving = bay.get("_moving")
        if bay.get("dismounting") or ((moving is Array or moving is Dictionary) and not moving.is_empty()) or (r.count>=0 and count!=r.count):
            r.hold = 1.5
        r.count = count
    _utility_doors(r)
    # The stock APC ramp is upright with an identity basis when closed.
    if is_instance_valid(r.ramp) and r.ramp.basis.orthonormalized().get_rotation_quaternion().angle_to(Quaternion.IDENTITY) > 0.05:
        r.hold = maxf(r.hold,0.8)
    if absf(travel)>maxf(.01,dt*.65) or absf(turn)>dt*0.3:
        r.hold = 0
    r.open = move_toward(r.open,1.0 if r.hold>0 else 0.0,dt*1.6)
    p.DoorR.rotation.y = smoothstep(0,1,r.open)*1.85
    p.DoorL.rotation.y = -p.DoorR.rotation.y

func _patch(row,current,allow_ammo=true):
    if not row is Array: return
    for c in row:
        if not is_instance_valid(c) or not c is Control: continue
        var tile = c.get("card")
        var menu := tile is Dictionary
        var tool = tile.get("tool") if menu else c.get("tool")
        var ammo = allow_ammo and ammo_tool >= 0 and tool == ammo_tool
        if tool != tool_id and not ammo: continue
        if menu:
            if not tile.get("vehicle") or not is_instance_valid(c.get("_pic")): continue
        elif not c.get("label") is String or not "texture" in c:
            continue
        var picture = _icon_for(tool)
        current[c] = true
        if not cards.has(c) or cards[c][5] != tool:
            if menu:
                cards[c] = [true,tile,c.tex,c._pic.tex,c.tooltip_text,tool]
                if not ammo: c.card = tile.duplicate()
            else:
                cards[c] = [false,c.label,c.texture,c._image.texture if c.get("_image") is TextureRect else null,c.tooltip_text,tool]
        if menu:
            if (ammo or c.card.name==TITLE.to_upper()) and c.tex==picture and c._pic.tex==picture: continue
            if not ammo: c.card.name = TITLE.to_upper()
            c.tex = picture
            c._pic.tex = picture
            c._pic.queue_redraw()
        else:
            if (ammo or c.label==TITLE.to_upper()) and c.texture==picture: continue
            if not ammo: c.label = TITLE.to_upper()
            c.texture = picture
            if c.get("_image") is TextureRect: c._image.texture = picture
            if c.get("_face") is CanvasItem: c._face.queue_redraw()
        if not ammo: c.tooltip_text = TITLE+"\nTransport for wounded, prisoners and ammunition"
        c.queue_redraw()

func _release(current):
    for c in cards.keys():
        if current.has(c): continue
        var old = cards[c]
        cards.erase(c)
        if not is_instance_valid(c): continue
        if old[0]:
            if not c.get("card") is Dictionary or c.card.get("tool")!=old[5]: continue
            if old[5]==tool_id: c.card = old[1]
            c.tex = old[2]
            if is_instance_valid(c.get("_pic")):
                c._pic.tex = old[3]
                c._pic.queue_redraw()
        else:
            if c.get("tool")!=old[5]: continue
            if old[5]==tool_id: c.label = old[1]
            c.texture = old[2]
            if c.get("_image") is TextureRect: c._image.texture = old[3]
            if c.get("_face") is CanvasItem: c._face.queue_redraw()
        if old[5]==tool_id: c.tooltip_text = old[4]
        c.queue_redraw()

func _restore_marks():
    if figure_cache is Dictionary:
        for key in originals:
            if figure_cache.get(key)==mark:
                figure_cache[key] = originals[key]
        if is_instance_valid(marks): marks.set("_baked_for",0.0)
    originals.clear()
    figure_cache = null
    marks = null
    logged = false

func _sync_marks(cmd):
    if not figures or not mark: return
    var next = cmd.get("_unit_marks") if is_instance_valid(cmd) else null
    if not is_instance_valid(cmd):
        _restore_marks()
        return
    var cache = figures.cache()
    if not cache is Dictionary: return
    if not is_same(figure_cache,cache):
        _restore_marks()
        figures.prepare()
        figure_cache = cache
    var key = figures.key()
    var dirty = marks != next
    marks = next
    for entry in figures.marker_keys():
        if cache.has(entry) and cache[entry]!=mark:
            originals[entry] = cache[entry]
            cache[entry] = mark
            dirty = true
    if dirty and is_instance_valid(marks): marks.set("_baked_for",0.0)
    if not logged and is_instance_valid(marks) and cache.has(key):
        api.log_info("Fuchs marker "+key+" ready. APC entries: "+str(cache.keys().filter(func(k): return str(k).begins_with("0|") and str(k).ends_with("|1"))))
        logged = true

func _scan(game,cmd,offline):
    _sync_marks(cmd if offline else null)
    var current := {}
    var live := {}
    if is_instance_valid(game):
        for v in api.get_vehicles():
            if not is_instance_valid(v) or not v is Node3D or not v.is_inside_tree() or v.get("dead") or not _eligible(v): continue
            var id = v.get_instance_id()
            live[id] = true
            if not rigs.has(id): _attach(v)
        var sb = game.get("sandbox")
        var tray = sb.get("_tray") if is_instance_valid(sb) else null
        if is_instance_valid(tray) and tray.get("_faction")==0: _patch(tray.get("_cards"),current)
        var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
        if is_instance_valid(bar) and bar.get("_grid") is Node: _patch(bar._grid.get_children(),current,figures and figures.west(api.get_player_team()))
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
    if is_instance_valid(selected) and selected.get("vm") is Dictionary and selected.vm.has("_bw_fuchs"):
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
    if not c.get("vm") is Dictionary or c.vm.is_empty() or c.vm.has("_bw_fuchs"): return
    selected = c
    native_vm = c.vm
    var vm = native_vm.duplicate()
    vm._bw_fuchs = true
    var ammo = rigs[d._hulls[0].get_instance_id()].ammo
    if not ammo: vm.name = TITLE
    if not ammo and vm.get("arms") is Array:
        vm.arms = vm.arms.filter(func(row): return not (row is Dictionary and str(row.get("word","")).to_upper() in ["HEAVY MG","HMG","MG3"]))
    var photo = ammo_portrait if ammo else portrait
    if photo: vm.photo = photo
    c.show_hull(vm)

# RtsSidebar._texture_for(tool) supplies the next update_view and rebuilt tiles.
var _rts_cache
var _rts_originals := {}

func _bind_rts_cache(cmd):
    var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
    var cache = bar.get("_texture_cache") if is_instance_valid(bar) else null
    if not is_same(cache, _rts_cache):
        for tool in _rts_originals:
            if _rts_cache.get(tool) == _icon_for(tool):
                _rts_cache[tool] = _rts_originals[tool]
        _rts_originals.clear()
        _rts_cache = cache

# The RTS sidebar refreshes its picture independently of the card label.
# Check only tracked tiles after the HUD update, between full vehicle scans.
func _sync_rts_icons():
    if not icon: return
    for c in cards:
        if not is_instance_valid(c) or cards[c][0] or c.get("tool") != cards[c][5]: continue
        var picture = _icon_for(c.tool)
        if _rts_cache is Dictionary and c.tool is int and c.tool >= 0:
            var stock = _rts_cache.get(c.tool)
            if stock is Texture2D and stock != picture:
                _rts_originals[c.tool] = stock
                _rts_cache[c.tool] = picture
            # A newly built tile can already contain our picture. Keep undo clean.
            if _rts_originals.has(c.tool):
                var saved = cards[c]
                if saved[2] == picture: saved[2] = _rts_originals[c.tool]
                if saved[3] == picture: saved[3] = _rts_originals[c.tool]
        if not c.is_visible_in_tree(): continue
        var pic = c.get("_image")
        # update_view can reset just the name while the cached picture stays correct.
        var rename = c.tool == tool_id and c.label != TITLE.to_upper()
        var repaint = c.texture != picture or (pic is TextureRect and pic.texture != picture)
        if not rename and not repaint: continue
        if rename: c.label = TITLE.to_upper()
        if repaint:
            c.texture = picture
            if pic is TextureRect: pic.texture = picture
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
    if is_instance_valid(cmd): _sync_rts_icons()
    for id in rigs.keys():
        var r = rigs[id]
        if not is_instance_valid(r.v) or not is_instance_valid(r.art) or r.v.get("dead"):
            _remove(id)
        else:
            _animate(r,dt)
    _hud(cmd)

func _mod_unload():
    _bind_rts_cache(null)
    set_process(false)
    _restore_marks()
    _clear_card()
    _release({})
    for id in rigs.keys(): _remove(id)
    if is_instance_valid(template): template.free()
    template = null
    api = null

func _exit_tree():
    _mod_unload()

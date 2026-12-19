extends Node

const TITLE = "NH90 TTH"
var mg3 := {}
var api
var game
var template
var rigs := {}
var timer := 0.0
var icon
var photo
var badge
var badge_cache
var original_badge
var marks
var cards := {}
var selected
var native_vm

func _mod_init(a):
    api = a
    process_priority = 1020
    var bridge = api.load_script("game.gd")
    var model = api.load_script("mg3.gd")
    if bridge and model:
        var image = Image.load_from_file(api.mod_dir.path_join("NH90.png"))
        if image and not image.is_empty():
            # The purchase tile stretches its texture across the whole picture.
            # Reserve space above and below for the count and unit name.
            image.convert(Image.FORMAT_RGBA8)
            var frame = Image.create(624, 408, false, Image.FORMAT_RGBA8)
            var offset = (frame.get_size() - image.get_size()) / 2
            frame.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), offset)
            frame.generate_mipmaps()
            icon = ImageTexture.create_from_image(frame)
            # Keep only the NH90 outline for the monochrome unit markers.
            var mask = image.get_region(image.get_used_rect())
            mask.resize(192, roundi(192.0 * mask.get_height() / mask.get_width()), Image.INTERPOLATE_LANCZOS)
            for y in mask.get_height():
                for x in mask.get_width():
                    mask.set_pixel(x, y, Color(1, 1, 1, mask.get_pixel(x, y).a))
            mask.generate_mipmaps()
            badge = ImageTexture.create_from_image(mask)
            # HullCard expects a 176 x 106 portrait, unlike the purchase tile.
            var portrait = Image.create(176, 106, false, Image.FORMAT_RGBA8)
            var fit = minf(160.0 / image.get_width(), 92.0 / image.get_height())
            var size = Vector2i((Vector2(image.get_size()) * fit).round())
            image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
            portrait.blit_rect(image, Rect2i(Vector2i.ZERO, size), (portrait.get_size() - size) / 2)
            photo = ImageTexture.create_from_image(portrait)
        mg3 = model.new().build()
        game = bridge.new()
        template = _prepare(api.load_gltf("NH90.glb"))
    if not template:
        api.log_warn("NH90 TTH nicht verfügbar. UH-60 bleibt aktiv.")
    set_process(template != null)

func _prepare(source):
    if not source: return null
    var art := Node3D.new()
    art.name = "BundeswehrNH90"
    art.add_child(source)
    # +X to -Z, wheels at ground level, mast above the vehicle origin.
    source.rotation.y = PI / 2
    source.position = Vector3(0, .028, -.558114)
    for key in ["Helice_Ls_1_3", "Helice_Ls_2_6"]:
        var blade = source.find_child(key, true, false)
        if not blade:
            art.free()
            return null
        # Preserve the imported basis below a pivot aligned with the flight axes.
        var pose = blade.transform
        var parent = blade.get_parent()
        while parent != art:
            pose = parent.transform * pose
            parent = parent.get_parent()
        var pivot := Node3D.new()
        pivot.name = "MainRotor" if key == "Helice_Ls_1_3" else "TailRotor"
        pivot.position = pose.origin
        art.add_child(pivot)
        blade.owner = null
        for part in blade.find_children("*", "", true, false):
            part.owner = null
        blade.get_parent().remove_child(blade)
        pivot.add_child(blade)
        blade.transform = Transform3D(pose.basis, Vector3.ZERO)
    return art

func _eligible(v):
    return is_instance_valid(v) and v.is_inside_tree() and not v.get("dead") \
        and not v.has_meta("ctd_recon") and not v.has_meta("ctd_airframe") and game.matches(v)

func _fit_guns(art, door):
    var mounts := []
    if not is_instance_valid(door) or not door.get("guns") is Array: return mounts
    for gun in door.guns:
        var root = gun.get("root")
        var cradle = gun.get("cradle")
        var muzzle = gun.get("muzzle")
        if not is_instance_valid(root) or not is_instance_valid(cradle) or not is_instance_valid(muzzle) or not gun.has("rest"):
            continue
        var side = signf(gun.rest.origin.x)
        if side == 0: side = signf(-gun.rest.basis.z.x)
        var panel = art.find_child("Doorl_9" if side < 0 else "Doorr_10",true,false)
        if not panel: continue
        # The glass is a separate mesh in each sliding door.
        var glass = panel.get_node_or_null("Object_17" if side < 0 else "Object_20")
        if not glass: continue
        var center = glass.to_global(glass.get_aabb().get_center())
        var parent = root.get_parent()
        var body = mg3.body.duplicate()
        var base = mg3.base.duplicate()
        cradle.add_child(body)
        root.add_child(base)
        mounts.append({"gun":gun, "pose":root.transform, "rest":gun.rest,
            "tip":muzzle.transform, "body":body, "base":base})
        glass.visible = false
        var outward = art.global_basis * Vector3(side,0,0)
        root.position = parent.to_local(center + outward*.06)
        root.scale = Vector3.ONE * outward.length() / parent.global_basis.x.length()
        gun.rest = Transform3D(gun.rest.basis.orthonormalized().scaled(root.scale),root.position)
        # The front rim is the most forward point of the MG3 mesh.
        var end = body.to_global(Vector3(0, .022, body.get_aabb().position.z))
        muzzle.position = muzzle.get_parent().to_local(end)
    return mounts

func _attach(v):
    var f = v.get("heli")
    if not is_instance_valid(f) or not is_instance_valid(f.get("_rotor")) or not is_instance_valid(f.get("_tail")):
        return
    var stock = f._rotor.get_parent()
    if not stock: return
    var art = template.duplicate()
    var main = art.get_node("MainRotor")
    var tail = art.get_node("TailRotor")
    if f.get("mast_y") is float and f.mast_y > 0:
        art.scale *= f.mast_y / main.position.y
    var hidden := {}
    var meshes = stock.find_children("*", "VisualInstance3D", true, false)
    # Replace the UH-60 geometry while keeping the native aiming nodes.
    var door = f.get("door_gun")
    var effects := {}
    if is_instance_valid(door) and door.get("guns") is Array:
        for gun in door.guns:
            var muzzle = gun.get("muzzle")
            if is_instance_valid(muzzle):
                effects[muzzle] = true
                for effect in muzzle.find_children("*", "VisualInstance3D", true, false):
                    effects[effect] = true
            var mount = gun.get("root")
            if not is_instance_valid(mount): continue
            if mount is GeometryInstance3D: meshes.append(mount)
            meshes.append_array(mount.find_children("*", "GeometryInstance3D", true, false))
    if v.get("_mark_plates") is Array:
        meshes.append_array(v._mark_plates)
    for m in meshes:
        if is_instance_valid(m) and m.layers and not effects.has(m):
            hidden[m] = m.layers
            m.layers = 0
    stock.add_child(art)
    var mounts = _fit_guns(art, door)
    rigs[v.get_instance_id()] = {"v":v, "f":f, "art":art, "main":main, "tail":tail,
        "hidden":hidden, "title":f.airframe_name, "mounts":mounts}
    f.airframe_name = TITLE

func _remove(id):
    var r = rigs[id]
    for item in r.mounts:
        if is_instance_valid(item.base): item.base.free()
        if is_instance_valid(item.body): item.body.free()
        if is_instance_valid(item.gun.root):
            item.gun.root.transform = item.pose
            item.gun.rest = item.rest
        if is_instance_valid(item.gun.muzzle): item.gun.muzzle.transform = item.tip
    for m in r.hidden:
        if is_instance_valid(m) and m.layers == 0:
            m.layers = r.hidden[m]
    if is_instance_valid(r.f) and r.f.airframe_name == TITLE:
        r.f.airframe_name = r.title
    if is_instance_valid(r.art): r.art.free()
    rigs.erase(id)

func _patch(row, current):
    if not row is Array: return
    for c in row:
        if not is_instance_valid(c) or not c is Control: continue
        var menu = c.get("card") is Dictionary
        var tool = c.card.get("tool") if menu else c.get("tool")
        var label = c.card.get("name") if menu else c.get("label")
        if not label is String: continue
        var stock = label.to_upper().replace("-", "").replace(" ", "") in ["UH60","UH60BLACKHAWK","BLACKHAWK"]
        if tool != game.tool() and not stock and not (cards.has(c) and label == TITLE): continue
        current[c] = true
        if menu:
            if not is_instance_valid(c.get("_pic")) or not "tex" in c: continue
            if not cards.has(c) or c.card.get("name") != TITLE:
                cards[c] = [true, c.card, c.tex, c._pic.tex, c.tooltip_text]
                c.card = c.card.duplicate()
            if label == TITLE and c.tex == icon and c._pic.tex == icon: continue
            c.card.name = TITLE
            c.tex = icon
            c._pic.tex = icon
            c._pic.queue_redraw()
        else:
            if not "texture" in c: continue
            var pic = c.get("_image")
            if not cards.has(c) or label != TITLE:
                cards[c] = [false, label, c.texture, pic.texture if pic is TextureRect else null, c.tooltip_text]
            if label == TITLE and c.texture == icon and (not pic is TextureRect or pic.texture == icon): continue
            c.label = TITLE
            c.texture = icon
            if pic is TextureRect: pic.texture = icon
            if c.get("_face") is CanvasItem: c._face.queue_redraw()
        c.tooltip_text = TITLE + " · Transporthubschrauber"
        c.queue_redraw()

func _release(current):
    for c in cards.keys():
        if current.has(c): continue
        var old = cards[c]
        cards.erase(c)
        if not is_instance_valid(c): continue
        if old[0]:
            if not c.get("card") is Dictionary or c.card.get("name") != TITLE: continue
            c.card = old[1]
            c.tex = old[2]
            if is_instance_valid(c.get("_pic")):
                c._pic.tex = old[3]
                c._pic.queue_redraw()
        else:
            if c.get("label") != TITLE: continue
            c.label = old[1]
            c.texture = old[2]
            if c.get("_image") is TextureRect: c._image.texture = old[3]
            if c.get("_face") is CanvasItem: c._face.queue_redraw()
        c.tooltip_text = old[4]
        c.queue_redraw()

func _restore_badge():
    if badge_cache is Dictionary and badge_cache.get(game.badge_key()) == badge:
        badge_cache[game.badge_key()] = original_badge
        if is_instance_valid(marks): marks.set("_baked_for", 0.0)
    badge_cache = null
    original_badge = null
    marks = null

func _unit_badge(cmd):
    var next = cmd.get("_unit_marks") if is_instance_valid(cmd) else null
    if not is_instance_valid(cmd) or not badge:
        _restore_badge()
        return
    var key = game.badge_key()
    if badge_cache is Dictionary and badge_cache.get(key) == badge:
        if marks != next and is_instance_valid(next):
            marks = next
            marks.set("_baked_for", 0.0)
        return
    _restore_badge()
    var cache = game.figures()
    if not cache is Dictionary or not cache.has(key): return
    original_badge = cache[key]
    badge_cache = cache
    cache[key] = badge
    marks = next
    # UnitMarks bakes the sheet once per display scale.
    if is_instance_valid(marks): marks.set("_baked_for", 0.0)

func _ui(offline, scene):
    var current := {}
    var cmd = scene.get("command") if is_instance_valid(scene) else null
    _unit_badge(cmd)
    if is_instance_valid(scene):
        var sb = scene.get("sandbox")
        var tray = sb.get("_tray") if is_instance_valid(sb) else null
        if is_instance_valid(tray) and tray.get("_faction") == game.west():
            _patch(tray.get("_cards"), current)
        var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
        if is_instance_valid(bar) and bar.get("_grid") is Node:
            _patch(bar._grid.get_children(), current)
    elif offline:
        var menu = get_tree().root.get_node_or_null("Main/TesterMenu")
        var picker = menu.find_child("AutoBattler", true, false) if menu else null
        if picker and picker.is_visible_in_tree() and not picker.get("lobby_mode") and not picker.get("_net_role") and is_instance_valid(picker.get("battle")):
            var rows = picker.get("_cards")
            var sides = picker.battle.get("factions")
            if rows is Array and sides is Array:
                for i in mini(rows.size(), sides.size()):
                    if sides[i] == game.west(): _patch(rows[i], current)
    _release(current)
    _bind_rts_cache(cmd)

# The game can rebuild the dossier between two vehicle scans.
func _selection(scene):
    var cmd = scene.get("command") if is_instance_valid(scene) else null
    var d = cmd.get("_dossier") if is_instance_valid(cmd) else null
    var card = null
    if is_instance_valid(d) and d.get("_hulls") is Array and d._hulls.size() == 1 and is_instance_valid(d._hulls[0]) and rigs.has(d._hulls[0].get_instance_id()):
        card = d.get("_hull_card")
    if selected != card:
        if is_instance_valid(selected) and selected.get("vm") is Dictionary and selected.vm.has("_bw_nh90") and selected.vm.get("name") == TITLE:
            selected.show_hull(native_vm)
        selected = card
        native_vm = null
    if not is_instance_valid(card) or not card.get("vm") is Dictionary or card.vm.is_empty(): return
    if card.vm.get("name") == TITLE and card.vm.get("photo") == photo: return
    native_vm = card.vm.duplicate()
    native_vm.erase("_bw_nh90")
    var vm = native_vm.duplicate()
    vm._bw_nh90 = true
    vm.name = TITLE
    vm.photo = photo
    card.show_hull(vm)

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
        if not is_instance_valid(c) or cards[c][0] or c.get("tool") != game.tool(): continue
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
    var active = api and api.is_in_match() and not api.is_online_mp()
    var scene = api.get_game() if active else null
    timer -= dt
    if timer <= 0 or (not active and not rigs.is_empty()):
        timer = .15
        if active:
            for v in api.get_vehicles():
                if _eligible(v) and not rigs.has(v.get_instance_id()):
                    _attach(v)
        if icon: _ui(not api.is_online_mp(), scene)
    if active: _sync_rts_icons()
    for id in rigs.keys():
        var r = rigs[id]
        if not active or not _eligible(r.v) or not is_instance_valid(r.f) or r.v.heli != r.f \
                or not is_instance_valid(r.art) or not is_instance_valid(r.f._rotor) or not is_instance_valid(r.f._tail):
            _remove(id)
            continue
        r.main.rotation.y = r.f._rotor.rotation.y
        r.tail.rotation.x = r.f._tail.rotation.x
    if photo: _selection(scene)

func _mod_unload():
    _bind_rts_cache(null)
    set_process(false)
    _selection(null)
    _ui(false, null)
    for id in rigs.keys(): _remove(id)
    if is_instance_valid(template): template.free()
    for part in mg3.values(): part.free()
    mg3.clear()
    template = null
    api = null

func _exit_tree():
    _mod_unload()

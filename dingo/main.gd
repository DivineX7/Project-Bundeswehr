extends Node

const TITLE = "Dingo 2"
var api
var bridge
var template
var icon
var mark
var rigs := {}
var cards := {}
var selected
var native_vm := {}
var timer := 0.0
var tool_id := -1

func _mod_init(a):
    set_process(false)
    api = a
    process_priority = 1018
    var script = api.load_script("game.gd")
    if not script: return
    bridge = script.new()
    tool_id = bridge.tool()
    var image := Image.load_from_file(api.mod_dir.path_join("Dingo.png"))
    if not image or image.is_empty(): return
    image.generate_mipmaps()
    icon = ImageTexture.create_from_image(image)
    template = api.load_gltf("Dingo.glb")
    if not template: return
    for part in ["Tourelle_01_25","Axe_Canon_01_21","Canon_01_19","Roue_01_15","Roue_Droite_01_16","Roue_Gauche_01_17"]:
        if not template.find_child(part,true,false):
            api.log_warn("Dingo missing "+part)
            return
    var profile := Image.load_from_file(api.mod_dir.path_join("DingoMark.png"))
    if profile and not profile.is_empty():
        profile.generate_mipmaps()
        mark = ImageTexture.create_from_image(profile)
        if not api.is_online_mp(): bridge.sync_mark(mark)
    if api.has_method("on"): api.on("vehicle_spawned",_spawned)
    set_process(true)

func _eligible(v):
    return is_instance_valid(v) and v is Node3D and v.is_inside_tree() and not v.get("dead") and bridge.matches(v)

func _spawned(v):
    if api and _eligible(v): _spawn_ready.call_deferred(v)

func _spawn_ready(v):
    if api and _eligible(v) and not rigs.has(v.get_instance_id()) and not api.is_online_mp() and api.is_in_match():
        _attach(v)

func _attach(v):
    var model = v.get_node_or_null("Model")
    if not model: return
    # Depending on suspension, the hull sits directly under Model or under Sprung.
    var body = model.get_node_or_null("Sprung")
    if not body or not body.has_node("Hull"): body = model
    if not body.has_node("Hull") or not v._mg or not v._mg_barrel or not v._mg_muzzle: return
    var hidden := {}
    var meshes = model.find_children("*","MeshInstance3D",true,false)
    if v.get("_mark_plates") is Array: meshes.append_array(v._mark_plates)
    for m in meshes:
        if is_instance_valid(m) and m is MeshInstance3D and m.layers: hidden[m] = m.layers
    var art = template.duplicate()
    art.name = "BundeswehrDingo"
    # GLB forward is +X. Keep the imported root transform.
    art.rotate_y(PI/2)
    body.add_child(art)
    var tip := Marker3D.new()
    art.find_child("Canon_01_19",true,false).add_child(tip)
    tip.position.x = .366
    var r = {"v":v,"art":art,"hidden":hidden,"pose":v.global_transform,
        "turret":art.find_child("Tourelle_01_25",true,false),
        "gun":art.find_child("Axe_Canon_01_21",true,false),
        "rear":art.find_child("Roue_01_15",true,false),
        "front":[art.find_child("Roue_Droite_01_16",true,false),art.find_child("Roue_Gauche_01_17",true,false)],
        "roll":0.0,"steer":0.0,"tip":tip,"muzzle":v._mg_muzzle,"original":v._mg_muzzle.position}
    for m in hidden: m.layers = 0
    rigs[v.get_instance_id()] = r
    _animate(r,0.0)

func _animate(r,dt):
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2: travel = 0
    var steer := clampf(atan(turn*3.812/travel),-.55,.55) if absf(travel)>.0001 else 0.0
    r.steer = move_toward(r.steer,steer,dt*3)
    r.roll = wrapf(r.roll-travel/.599,-PI,PI)
    r.rear.rotation.z = r.roll
    for w in r.front: w.rotation = Vector3(0,r.steer,r.roll)
    # Native MaxxPro handles targeting, firing, ammunition and recoil.
    r.turret.rotation.y = r.v._mg.rotation.y
    r.gun.rotation.z = r.v._mg_barrel.rotation.x
    r.gun.position.x = -.001 - (r.v._mg_barrel.position.z-r.v._mg_barrel_rest_z)
    r.muzzle.global_position = r.tip.global_position

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    if is_instance_valid(r.muzzle): r.muzzle.position = r.original
    for m in r.hidden:
        if is_instance_valid(m): m.layers = r.hidden[m]
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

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
        c.tooltip_text = TITLE+"\nProtected patrol vehicle with heavy MG"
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
    bridge.sync_mark(mark if offline else null)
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
    if is_instance_valid(selected) and selected.get("vm") is Dictionary and selected.vm.has("_bw_dingo"):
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
    if not c.get("vm") is Dictionary or c.vm.is_empty() or c.vm.has("_bw_dingo"): return
    selected = c
    native_vm = c.vm
    var vm = native_vm.duplicate()
    vm._bw_dingo = true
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
    if is_instance_valid(cmd): _sync_rts_icons()
    for id in rigs.keys():
        var r = rigs[id]
        if not is_instance_valid(r.v) or not is_instance_valid(r.art) or not is_instance_valid(r.muzzle) or not is_instance_valid(r.v._mg_barrel) or not is_instance_valid(r.v._mg) or r.v.get("dead"):
            _remove(id)
        else:
            _animate(r,dt)
    _hud(cmd)

func _mod_unload():
    _bind_rts_cache(null)
    set_process(false)
    if bridge: bridge.sync_mark(null)
    _clear_card()
    _release({})
    for id in rigs.keys(): _remove(id)
    if is_instance_valid(template): template.free()
    template = null
    api = null

func _exit_tree():
    _mod_unload()

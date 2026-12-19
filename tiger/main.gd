extends Node

const TITLE = "Tiger UHT"
const INTERVAL = 60.0/500
const ROUNDS = 800
const PRICE = .85
const HEALTH = .90
const TURN = 1.15
const ACCEL = 1.10
var api
var game
var template
var kit
var rigs := {}
var price := []
var timer := 0.0
var warned := false
var card
var previous
var labels := {}
var menu_cards := {}
const APACHE_NAMES = ["AH-64","AH-64 APACHE","APACHE","AH-64D","AH-64D APACHE","AH-64 GUNSHIP","AH-64D GUNSHIP"]
const TOOLTIP = TITLE+" · 12,7 mm MG · 8 PARS 3 LR · 38 × 70 mm"
var icon
var portrait
var mark
var saved_mark
var marked := false
var marks

func _mod_init(a):
    api = a
    process_priority = 1020
    var image = Image.load_from_file(api.mod_dir.path_join("Tiger.png"))
    if image and not image.is_empty():
        image.generate_mipmaps()
        icon = ImageTexture.create_from_image(image)
        image.clear_mipmaps()
        image.resize(176,106,Image.INTERPOLATE_LANCZOS)
        portrait = ImageTexture.create_from_image(image)
    var bridge = api.load_script("game.gd")
    var model = api.load_script("model.gd")
    var source = api.load_gltf("Tiger.glb")
    if bridge and model and source:
        game = bridge.new()
        template = model.new().build(source)
    elif source:
        source.free()
    if not template:
        api.log_warn("Tiger UHT: Modell oder Skript fehlt, Apache bleibt aktiv.")
        set_process(false)
        return
    kit = game.heavy()
    if not kit:
        api.log_warn("Tiger UHT: Kein schweres MG verfügbar, Apache bleibt aktiv.")
        set_process(false)
        return
    kit.damage = 42.0
    kit.fire_interval = INTERVAL
    kit.mag_size = ROUNDS
    var silhouette = Image.load_from_file(api.mod_dir.path_join("Tiger-Mark.png"))
    if silhouette and not silhouette.is_empty():
        silhouette.generate_mipmaps()
        mark = ImageTexture.create_from_image(silhouette)
    get_tree().node_added.connect(_added)
    set_process(true)

func _group_mark(enabled):
    if not mark or not game: return
    var scene = api.get_game() if enabled else null
    var cmd = scene.get("command") if is_instance_valid(scene) else null
    var next = cmd.get("_unit_marks") if is_instance_valid(cmd) else null
    if not enabled and not marked: return
    var cache = game.figures()
    var key = game.figure_key()
    if not cache is Dictionary or not cache.has(key): return
    if enabled:
        if cache.get(key)==mark:
            if marks==next: return
        else:
            saved_mark = cache[key]
            cache[key] = mark
        marked = true
        marks = next
    else:
        marked = false
        if cache.get(key)!=mark: return
        cache[key] = saved_mark
        saved_mark = null
    # Invalidate the cached symbol sheet only when the image or HUD changes.
    if is_instance_valid(marks): marks.set("_baked_for",0.0)
    if not enabled:
        cmd = marks.get("command") if is_instance_valid(marks) else null
        marks = null
    # Keep the native stack count, selection outline and health bar.
    var roster = cmd.get("_unit_roster") if is_instance_valid(cmd) else null
    if is_instance_valid(roster) and roster.get("_items") is Array:
        for item in roster._items:
            if is_instance_valid(item) and item is Control: item.queue_redraw()

func _active():
    return api and not api.is_online_mp() and api.is_in_match()

func _pricing(on):
    if not price.is_empty() and not on:
        var costs = game.costs()
        if price[0] < costs.size() and costs[price[0]] == price[2]:
            costs[price[0]] = price[1]
        price.clear()
    elif on and price.is_empty():
        var index = game.tool()
        var costs = game.costs()
        if index >= 0 and index < costs.size() and costs[index] > 0:
            price = [index,costs[index],roundi(costs[index]*PRICE)]
            costs[index] = price[2]
        elif not warned:
            api.log_warn("Tiger UHT: Apache-Preis nicht gefunden.")
            warned = true

func _change(r,key,value):
    r.saved[key] = [r.f.get(key),value]
    r.f.set(key,value)

func _store(r,key,capacity):
    var f = r.f
    var limit = key+"_max"
    var missing = maxi(0,f.get(limit)-f.get(key))
    _change(r,limit,capacity)
    f.set(key,maxi(0,capacity-missing))
    r.stores.append(key)

func _attach(v):
    var f = v.get("heli")
    if not v.is_inside_tree() or not is_instance_valid(f) or not is_instance_valid(f.get("_rotor")) or not is_instance_valid(f.get("_muzzle")):
        return
    var stock = f._rotor.get_parent()
    var art = template.duplicate()
    var r = {"v":v,"f":f,"art":art,"saved":{},"layers":{},"stores":[],
        "gun":art.get_node("Chin/MG"),"main":art.get_node("MainRotor"),
        "tail":art.get_node("TailRotor"),"velocity":f.get("_vel"),
        "ammo":ROUNDS,"counter":"","accel":false}
    var meshes = stock.find_children("*","VisualInstance3D",true,false)
    if v.get("_mark_plates") is Array:
        meshes.append_array(v._mark_plates)
    for mesh in meshes:
        if is_instance_valid(mesh) and mesh.layers:
            r.layers[mesh] = mesh.layers
            mesh.layers = 0
    stock.add_child(art)
    if f.get("mast_y") is float and f.mast_y>0:
        art.scale *= f.mast_y/r.main.position.y
    _launchers(r,stock)
    rigs[v.get_instance_id()] = r
    v.hp *= HEALTH
    _change(r,"airframe_name",TITLE)
    _change(r,"cannon_rate",INTERVAL)
    for field in ["cannon_sfx","cannon_sound"]:
        if f.get(field) is int:
            _change(r,field,game.hmg_sound())
    _change(r,"hover_yaw_rate",f.hover_yaw_rate*TURN)
    for key in ["yaw_rate","cruise_yaw_rate","turn_rate"]:
        if f.get(key) is float: _change(r,key,f.get(key)*TURN)
    for key in ["accel","acceleration","forward_accel"]:
        if f.get(key) is float:
            _change(r,key,f.get(key)*ACCEL)
            r.accel = true
            break
    _store(r,"hellfires",8)
    _store(r,"rockets",38)
    for key in ["cannon","cannon_ammo","cannon_rounds","rounds","ammo","shells"]:
        if f.get(key) is int and f.get(key+"_max") is int and f.get(key+"_max")>0:
            _store(r,key,ROUNDS)
            r.counter = key
            break
    r.last_rockets = f.rockets
    r.last_pars = f.hellfires
    r.returning = f.get("_going_home")
    api.log_info("Tiger UHT: %s, MG %s, Flugwerte %s" % [v.name,r.counter if r.counter else "lokal",r.saved])

func _place(r,node,point):
    r.launchers[node] = node.position
    node.global_position = point

func _launchers(r,stock):
    r.launchers = {}
    # Move the original markers so launch effects and projectiles share an origin.
    if r.f.get("_pods") is Array:
        for pod in r.f._pods:
            if not is_instance_valid(pod) or not pod is Node3D: continue
            var side = "PodL" if r.art.to_local(pod.global_position).x < 0 else "PodR"
            _place(r,pod,r.art.get_node(side+"/Exit").global_position)
    # Stock stations alternate left/right, then inner/outer, then upper/lower.
    for i in 8:
        var rail = stock.find_child("Hellfire"+str(i),true,false)
        if not rail is Node3D: continue
        var x = 1.27 if i%4 < 2 else 1.56
        var y = 1.42 if i < 4 else 1.13
        # Defilade spawns the missile nose 0.99 model units ahead of the rail.
        _place(r,rail,r.art.to_global(Vector3(-x if i%2==0 else x,y,-1.19+.99)))

func _added(node):
    if not rigs.is_empty() and node is Node3D and game.cannon(node):
        _round.call_deferred(node)

func _round(shot):
    if not _active() or not is_instance_valid(shot) or not shot.live or shot.net_cosmetic:
        return
    var v = shot.shooter
    if not is_instance_valid(v) or not rigs.has(v.get_instance_id()): return
    var r = rigs[v.get_instance_id()]
    var direction = shot._dir.normalized()
    # Keep Apache targeting and cadence, replace only its explosive cannon round.
    shot.live = false
    shot.queue_free()
    if not is_instance_valid(r.gun) or direction.is_zero_approx(): return
    if not r.counter:
        if r.ammo <= 0: return
        r.ammo -= 1
    r.gun.look_at(r.gun.global_position+direction,Vector3.UP if absf(direction.y)<.999 else Vector3.RIGHT)
    var tip = r.gun.get_node("Tip").global_position
    var original = v._mg_cls
    v._mg_cls = kit
    v._mg_rounds += 1
    # Let the native shot place the HMG sample at the moving muzzle.
    var fired = v._shoot_mg_at(tip,tip+direction*kit.sight_range,4,kit.sight_range,game.hmg_sound())
    v._mg_cls = original
    if fired and not r.has("reported_mg"):
        r.reported_mg = true
        api.log_info("Tiger UHT: 12,7 mm MG aktiv, Sound HULL_HMG")

func _update(r):
    var f = r.f
    var v = r.v
    if is_instance_valid(f._rotor): r.main.rotation.y = f._rotor.rotation.y
    if is_instance_valid(f._tail): r.tail.rotation.x = f._tail.rotation.x
    if is_instance_valid(f._muzzle):
        r.gun.global_basis = f._muzzle.global_basis.orthonormalized().scaled(Vector3.ONE*r.art.global_basis.x.length())
    # Keep the game's damage and lethal hit handling intact, including repairs.
    v.hp = minf(v.hp,v.max_hp()*HEALTH)
    if not r.accel and r.velocity is Vector3:
        var vel: Vector3 = f._vel
        var now = Vector2(vel.x,vel.z)
        var prior = Vector2(r.velocity.x,r.velocity.z)
        if now.length()>prior.length() and now.length()<f.top_speed:
            var speed = minf(f.top_speed,prior.length()+(now.length()-prior.length())*ACCEL)
            var adjusted = now.normalized()*speed
            f._vel = Vector3(adjusted.x,vel.y,adjusted.y)
        r.velocity = f._vel
    if not r.counter:
        var serviced = r.returning and not f.get("_going_home") and f.has_method("airborne") and not f.airborne()
        if serviced or f.rockets>r.last_rockets or f.hellfires>r.last_pars:
            r.ammo = ROUNDS
        r.returning = f.get("_going_home")
        r.last_rockets = f.rockets
        r.last_pars = f.hellfires
    for key in r.stores:
        if f.get(key)>f.get(key+"_max"): f.set(key,f.get(key+"_max"))

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    if is_instance_valid(r.v) and not r.v.dead and r.v.hp>0:
        r.v.hp = minf(r.v.max_hp(),r.v.hp/HEALTH)
    for node in r.launchers:
        if is_instance_valid(node): node.position = r.launchers[node]
    if is_instance_valid(r.art): r.art.free()
    for mesh in r.layers:
        if is_instance_valid(mesh) and mesh.layers==0: mesh.layers = r.layers[mesh]
    if not is_instance_valid(r.f): return
    for key in r.stores:
        var limit = key+"_max"
        if r.f.get(limit)==r.saved[limit][1]:
            var spent = r.f.get(limit)-r.f.get(key)
            r.f.set(key,maxi(0,r.saved[limit][0]-spent))
    for key in r.saved:
        if r.f.get(key)==r.saved[key][1]: r.f.set(key,r.saved[key][0])

func _menu_cards(tiles,index):
    for tile in menu_cards.keys():
        var old = menu_cards[tile]
        if not is_instance_valid(tile) or not is_same(tile.get("card"),old.copy):
            menu_cards.erase(tile)
        elif not tiles.has(tile):
            tile.card = old.original
            tile.tex = old.tex
            tile.tooltip_text = old.tooltip
            if is_instance_valid(tile.get("_pic")):
                tile._pic.tex = old.pic
                tile._pic.queue_redraw()
            tile.queue_redraw()
            menu_cards.erase(tile)
    for tile in tiles:
        if not tile is Control or not tile.get("card") is Dictionary: continue
        if not is_instance_valid(tile.get("_pic")) or not "tex" in tile or not "tex" in tile._pic: continue
        if not menu_cards.has(tile):
            var title = str(tile.card.get("name","")).strip_edges().to_upper()
            if title not in APACHE_NAMES and not (index>=0 and tile.card.get("tool")==index): continue
            # The sandbox can share the original card with other menus.
            var copy = tile.card.duplicate()
            menu_cards[tile] = {"original":tile.card,"copy":copy,"tex":tile.tex,"pic":tile._pic.tex,"tooltip":tile.tooltip_text}
            tile.card = copy
        elif tile.card.name==TITLE.to_upper() and tile.tex==icon and tile._pic.tex==icon:
            continue
        tile.card.name = TITLE.to_upper()
        if icon:
            tile.tex = icon
            tile._pic.tex = icon
            tile._pic.queue_redraw()
        tile.tooltip_text = TOOLTIP
        tile.queue_redraw()

func _labels(active):
    var scene = api.get_game() if active else null
    var cmd = scene.get("command") if is_instance_valid(scene) else null
    var sandbox = scene.get("sandbox") if is_instance_valid(scene) else null
    var tray = sandbox.get("_tray") if is_instance_valid(sandbox) else null
    _bind_rts_cache(cmd)
    var sidebar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
    var tiles := []
    if is_instance_valid(tray) and tray.get("_faction")==0 and tray.get("_cards") is Array:
        tiles.append_array(tray._cards)
    if is_instance_valid(sidebar) and sidebar.get("_grid") is Node:
        tiles.append_array(sidebar._grid.get_children())
    var index = game.tool() if active else -1
    _menu_cards(tiles,index)
    for tile in labels.keys():
        if not is_instance_valid(tile):
            labels.erase(tile)
        elif not tiles.has(tile) or tile.get("tool")!=labels[tile][2]:
            if tile.get("label")==TITLE.to_upper():
                tile.label = labels[tile][0]
                tile.tooltip_text = labels[tile][1]
                _picture(tile,labels[tile][3],labels[tile][4])
                tile.queue_redraw()
            labels.erase(tile)
    for tile in tiles:
        if not is_instance_valid(tile) or not tile is Control or tile.get("card") is Dictionary or not tile.get("label") is String: continue
        # Sandbox aircraft may have no entry in CommandLayer.TOOL_UNIT.
        var title = tile.label.to_upper().strip_edges()
        if not (index>=0 and tile.get("tool")==index) and title not in APACHE_NAMES:
            continue
        if tile.label!=TITLE.to_upper():
            if not labels.has(tile):
                var pic = tile.get("_image")
                labels[tile] = [tile.label,tile.tooltip_text,tile.get("tool"),tile.get("texture"),pic.texture if pic is TextureRect else null]
            tile.label = TITLE.to_upper()
            if icon: _picture(tile,icon,icon)
            tile.tooltip_text = TOOLTIP
            tile.queue_redraw()

func _picture(tile,texture,picture):
    if "texture" in tile: tile.texture = texture
    if tile.get("_image") is TextureRect: tile._image.texture = picture
    if tile.get("_face") is CanvasItem: tile._face.queue_redraw()

func _selection(active):
    var scene = api.get_game() if active else null
    var cmd = scene.get("command") if is_instance_valid(scene) else null
    var dossier = cmd.get("_dossier") if is_instance_valid(cmd) else null
    var next = dossier.get("_hull_card") if is_instance_valid(dossier) else null
    if not is_instance_valid(next) or not dossier.get("_hulls") is Array or dossier._hulls.size()!=1 or not is_instance_valid(dossier._hulls[0]) or not rigs.has(dossier._hulls[0].get_instance_id()):
        next = null
    if is_instance_valid(card) and card!=next and card.get("vm") is Dictionary and card.vm.has("_bw_tiger"):
        card.show_hull(previous)
    card = next
    if not is_instance_valid(card) or not card.get("vm") is Dictionary or card.vm.is_empty() or card.vm.has("_bw_tiger"): return
    previous = card.vm
    var vm = previous.duplicate(true)
    vm._bw_tiger = true
    vm.name = TITLE
    if portrait: vm.photo = portrait
    if vm.get("arms") is Array:
        for arm in vm.arms:
            if not arm is Dictionary: continue
            var word = str(arm.get("word","")).to_upper()
            if "HELLFIRE" in word or word=="GUIDED MISSILES": arm.word = "PARS 3 LR"
            elif "CANNON" in word or "30 MM" in word: arm.word = "12,7 MM MG"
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
    for c in labels:
        if not is_instance_valid(c) or c.get("tool") != labels[c][2] or not "texture" in c: continue
        if _rts_cache is Dictionary and c.tool is int and c.tool >= 0:
            var stock = _rts_cache.get(c.tool)
            if stock is Texture2D and stock != icon:
                _rts_originals[c.tool] = stock
                _rts_cache[c.tool] = icon
            # A newly built tile can already contain our icon. Keep undo clean.
            if _rts_originals.has(c.tool):
                var saved = labels[c]
                if saved[3] == icon: saved[3] = _rts_originals[c.tool]
                if saved[4] == icon: saved[4] = _rts_originals[c.tool]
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
    if not api or not template: return
    var active = _active()
    timer -= dt
    if timer<=0 or (not active and (marked or not price.is_empty() or not labels.is_empty() or not menu_cards.is_empty() or is_instance_valid(card))):
        timer = .15
        _group_mark(active)
        _pricing(active)
        if active:
            for v in api.get_vehicles():
                if is_instance_valid(v) and v.get("kind")==game.apache() and not v.dead and not rigs.has(v.get_instance_id()):
                    _attach(v)
        _labels(active)
    if active: _sync_rts_icons()
    for id in rigs.keys():
        var r = rigs[id]
        if not active or not is_instance_valid(r.v) or not is_instance_valid(r.f) or not is_instance_valid(r.art) or r.v.dead or r.v.heli!=r.f:
            _remove(id)
        else:
            _update(r)
    # The game rebuilds this card independently of the vehicle scan.
    _selection(active)

func _mod_unload():
    _bind_rts_cache(null)
    set_process(false)
    _group_mark(false)
    if is_inside_tree() and get_tree().node_added.is_connected(_added):
        get_tree().node_added.disconnect(_added)
    for id in rigs.keys(): _remove(id)
    _selection(false)
    _labels(false)
    _pricing(false)
    if is_instance_valid(template): template.free()
    template = null
    api = null

func _exit_tree():
    _mod_unload()

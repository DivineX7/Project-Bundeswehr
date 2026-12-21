extends Node

var api
var template
var rigs := {}
var timer := 0.0
var launcher_script
var price_script
var price_owner

# Preserve live references, timers and existing orders on the original node.
func _swap(node, script):
    var saved := {}
    var base: Script = GradLauncher if node is GradLauncher else SupplyNet
    for prop in base.get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            saved[prop.name] = node.get(prop.name)
    node.set_script(script)
    for field in saved:
        if not is_same(node.get(field), saved[field]):
            node.set(field, saved[field])

func _balance(gun):
    if gun.get_script()!=launcher_script.get_base_script(): return
    _swap(gun,launcher_script)
    # Keep partially spent stores and never re-apply the capacity difference
    # to a snapshot received from the host.
    gun.rounds = clampi(gun.rounds,0,gun.full_rounds())
    gun.owed = clampi(gun.owed,0,gun.rounds)

func _pricing(net):
    if is_same(net,price_owner): return
    if is_instance_valid(price_owner) and price_owner.get_script()==price_script:
        _swap(price_owner,price_script.get_base_script())
    price_owner = null
    if is_instance_valid(net) and net.get_script()==price_script.get_base_script():
        _swap(net,price_script)
        price_owner = net

func _mod_init(service):
    api = service
    launcher_script = api.load_script("launcher.gd")
    price_script = api.load_script("supply.gd")
    if not launcher_script or not price_script:
        api.log_error("MARS: Balancing-Skripte fehlen")
        return
    process_physics_priority = 105
    process_priority = 1100
    var image := Image.load_from_file(api.mod_dir.path_join("MARS.png"))
    if image and not image.is_empty():
        image.generate_mipmaps()
        icon = ImageTexture.create_from_image(image)
    template = api.load_gltf("MARS.glb")
    if template:
        for part in ["Rack","Ring","Hull","Track","Roll0","Roll1","Roll2","Roll3","Roll4","Roll5"]:
            if not template.find_child(part,true,false):
                api.log_error("MARS fehlt Bauteil "+part)
                template.free()
                template = null
                return

func _pivot(parent, title, offset):
    var pivot := Node3D.new()
    pivot.name = title
    parent.add_child(pivot)
    pivot.position = offset
    return pivot

func _eligible(v):
    return is_instance_valid(v) and v.is_inside_tree() and not v.dead and v.kind == Vehicle.Kind.GRAD and Game.faction_of(v.team)==Faction.Kind.BLUE and is_instance_valid(v.launcher)

func _attach(v):
    var model = v.get_node_or_null("Model")
    if not model: return
    var hidden := {}
    for mesh in model.find_children("*","MeshInstance3D",true,false):
        if mesh.layers: hidden[mesh] = mesh.layers
    if hidden.is_empty(): return
    var art = template.duplicate()
    art.name = "MARS"
    model.add_child(art)
    art.rotation.y = PI
    var ring = art.find_child("Ring",true,false)
    var rack = art.find_child("Rack",true,false)
    var yaw = _pivot(art,"Drehkranz",Vector3(0,1.15,-1.5))
    var pitch = _pivot(yaw,"Wiege",Vector3(0,.05,-1.1))
    ring.reparent(yaw,true)
    rack.reparent(pitch,true)
    var wheels := []
    for i in 6:
        var w = art.find_child("Roll"+str(i),true,false)
        var center = w.transform * w.get_aabb().get_center()
        var axle = _pivot(art,"Achse"+str(i),center)
        w.reparent(axle,true)
        wheels.append(axle)
    var arms := []
    for side in [-.84,.84]:
        var arm := MeshInstance3D.new()
        var box := BoxMesh.new()
        box.size = Vector3(.13,.13,1)
        box.material = ring.mesh.surface_get_material(0)
        arm.mesh = box
        yaw.add_child(arm)
        arm.position.x = side
        arms.append(arm)
    for mesh in hidden: mesh.layers = 0
    var r = {"v":v,"art":art,"hidden":hidden,"wheels":wheels,"arms":arms,"yaw":yaw,"pitch":pitch,"prev":v.global_position,"gun":v.launcher}
    r.old_tip = v.launcher._muzzle.transform
    _balance(v.launcher)
    rigs[v.get_instance_id()] = r
    _animate(r,0.0)

func _release(id):
    var r = rigs[id]
    if is_instance_valid(r.gun) and r.gun.get_script()==launcher_script:
        _swap(r.gun,launcher_script.get_base_script())
    if is_instance_valid(r.gun) and is_instance_valid(r.gun._muzzle): r.gun._muzzle.transform = r.old_tip
    for m in r.hidden:
        if is_instance_valid(m) and m.layers==0: m.layers = r.hidden[m]
    if is_instance_valid(r.art): r.art.free()
    rigs.erase(id)

func _physics_process(dt):
    if not api or not template: return
    if not api.is_in_match():
        _reset()
        return
    _enable()
    var game = api.get_game()
    _pricing(game.get("supply") if is_instance_valid(game) else null)
    timer -= dt
    if timer <= 0:
        timer = .2
        for v in api.get_vehicles():
            if _eligible(v) and not rigs.has(v.get_instance_id()): _attach(v)

    for id in rigs.keys():
        var r = rigs[id]
        if not _eligible(r.v) or not is_instance_valid(r.art) or r.v.launcher!=r.gun:
            _release(id)
        else:
            _animate(r,dt)

func _reset():
    _pricing(null)
    for id in rigs.keys(): _release(id)
    _shop(null)
    _clear_dossier()
    _disable()

func _mod_unload():
    _reset()
    if is_instance_valid(template): template.free()
    template = null
    api = null

func _exit_tree():
    _mod_unload()

func _animate(r,dt):
    var travel = (r.v.global_position-r.prev).dot(-r.v.global_basis.z.normalized())
    r.prev = r.v.global_position
    for axle in r.wheels:
        axle.rotate_x(travel/(.265*r.art.global_basis.y.length()))
    _aim(r,dt)
    for arm in r.arms:
        var a := Vector3(arm.position.x,0,.68)
        var b = r.pitch.transform * Vector3(a.x,.22,1.65)
        arm.position = (a+b)*.5
        arm.basis = Basis.looking_at(b-a,Vector3.RIGHT).scaled_local(Vector3(1,1,a.distance_to(b)))

func _aim(r,_dt):
    # The original Grad controls traverse, elevation, firing and return to rest.
    var gun = r.gun
    r.yaw.rotation.y = gun._yaw - PI
    r.pitch.rotation.x = -gun._elev
    if is_instance_valid(gun._muzzle):
        gun._muzzle.global_transform = r.pitch.global_transform * Transform3D(Basis(Vector3.UP,PI),Vector3(0,.44,3.15))

var added = null
var original = null
var labels := {}

func _enable():
    var row = Faction.ROSTER[Faction.Kind.BLUE]
    if Vehicle.Kind.GRAD in row: return
    original = row
    added = row.duplicate()
    added.append(Vehicle.Kind.GRAD)
    Faction.ROSTER[Faction.Kind.BLUE] = added

func _disable():
    if added!=null and is_same(Faction.ROSTER[Faction.Kind.BLUE],added):
        added.erase(Vehicle.Kind.GRAD)
        if added==original: Faction.ROSTER[Faction.Kind.BLUE] = original
    added = null
    original = null

var icon: Texture2D
var icon_cache
var cached_grad
var dossier_card
var dossier_panel
var native_name
var native_photo

func _process(_dt):
    if not api or not template or not icon: return
    var game = api.get_game() if api.is_in_match() else null
    var cmd = game.get("command") if is_instance_valid(game) else null
    var west = is_instance_valid(cmd) and cmd.team>=0 and Game.faction_of(cmd.team)==Faction.Kind.BLUE
    _shop(cmd.get("_rts_sidebar") if west else null)
    _dossier(cmd.get("_dossier") if is_instance_valid(cmd) else null)

func _redraw(c):
    if c.get("_face") is CanvasItem: c._face.queue_redraw()
    c.queue_redraw()

func _shop(bar):
    var grid = bar.get("_grid") if is_instance_valid(bar) else null
    var cache = bar.get("_texture_cache") if is_instance_valid(grid) else null
    var tool = CommandLayer.Tool.GRAD
    if not is_same(cache,icon_cache):
        if icon_cache is Dictionary and icon_cache.get(tool)==icon and cached_grad:
            icon_cache[tool] = cached_grad
        icon_cache = cache
        cached_grad = null
    if cache is Dictionary and cache.get(tool) is Texture2D and cache[tool]!=icon:
        cached_grad = cache[tool]
        cache[tool] = icon

    for c in labels.keys():
        if not is_instance_valid(c):
            labels.erase(c)
            continue
        if c.get_parent()==grid and c.get("tool")==tool: continue
        var saved = labels[c]
        labels.erase(c)
        # Recycled tiles may already belong to a different tool.
        if c.get("tool")!=tool: continue
        if c.label=="MARS": c.label = saved.label
        if c.texture==icon: c.texture = saved.texture
        if c.get("_image") is TextureRect and c._image.texture==icon: c._image.texture = saved.image
        if c.tooltip_text==saved.tip: c.tooltip_text = saved.stock_tip
        _redraw(c)
    if not is_instance_valid(grid): return
    for c in grid.get_children():
        if not c is Control or c.get("tool")!=tool or not c.get("label") is String or not "texture" in c: continue
        var pic = c.get("_image")
        var image = pic.texture if pic is TextureRect else null
        if not labels.has(c):
            labels[c] = {"label":c.label,"texture":cached_grad if c.texture==icon else c.texture,
                "image":cached_grad if image==icon else image,"stock_tip":c.tooltip_text,"tip":c.tooltip_text}
        # update_view can reset label, texture and child independently.
        if c.label!="MARS" or c.texture!=icon or (pic is TextureRect and image!=icon):
            c.label = "MARS"
            c.texture = icon
            if pic is TextureRect: pic.texture = icon
            _redraw(c)
        if "GRAD" in c.tooltip_text or "Grad" in c.tooltip_text:
            labels[c].stock_tip = c.tooltip_text
            labels[c].tip = c.tooltip_text.replace("GRAD","MARS").replace("Grad","MARS")
            c.tooltip_text = labels[c].tip

func _clear_dossier():
    if is_instance_valid(dossier_card):
        if dossier_card.draw.is_connected(_before_card_draw):
            dossier_card.draw.disconnect(_before_card_draw)
        if dossier_card.get("vm") is Dictionary and dossier_card.vm.get("_bw_mars",false):
            # Keep current ammunition, damage and crew data when handing the card back.
            var live = dossier_card.vm.duplicate()
            live.erase("_bw_mars")
            if live.get("name")=="MARS": live.name = native_name
            if live.get("photo")==icon: live.photo = native_photo
            dossier_card.show_hull(live)
    dossier_card = null
    dossier_panel = null
    native_name = null
    native_photo = null

func _selected_mars(d):
    return is_instance_valid(d) and d.get("_hulls") is Array and d._hulls.size()==1 and is_instance_valid(d._hulls[0]) and rigs.has(d._hulls[0].get_instance_id())

func _before_card_draw():
    # A shot can refresh the native card after _process. Never queue another draw here.
    if _selected_mars(dossier_panel) and dossier_panel.get("_hull_card")==dossier_card:
        _sync_dossier(true)

func _sync_dossier(drawing):
    var c = dossier_card
    if not c.get("vm") is Dictionary or c.vm.is_empty(): return
    var current = c.vm
    if current.get("name")=="MARS" and current.get("photo")==icon: return
    if current.get("name")!="MARS": native_name = current.get("name")
    if current.get("photo")!=icon: native_photo = current.get("photo")
    var vm = current.duplicate()
    vm._bw_mars = true
    vm.name = "MARS"
    vm.photo = icon
    if drawing:
        c.vm = vm
    else:
        c.show_hull(vm)

func _dossier(d):
    var c = d.get("_hull_card") if is_instance_valid(d) else null
    if not is_instance_valid(c) or not c.is_visible_in_tree() or not c.has_method("show_hull") or not _selected_mars(d):
        _clear_dossier()
        return
    if c!=dossier_card or d!=dossier_panel:
        _clear_dossier()
        dossier_card = c
        dossier_panel = d
        c.draw.connect(_before_card_draw)
    _sync_dossier(false)

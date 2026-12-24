extends RefCounted

const LEO = "Leopard 2A7V"
const LEO_TOOL = 34
const LEO_KIND = 7
const TITLE = "Marder 1A3"
const INFO = "Schützenpanzer der Bundeswehr für den Infanterietransport. 20-mm-Kanone, koaxiales MG3 und MILAN zur Panzerabwehr."
var game
var tool_id: int
var icon: Texture2D
var saved := {}
var dossier_card
var original := {}
var last_stock := []
var overlay: Label
var milan_marks := {}

# These two models keep the game's silhouette. Reuse its alpha and lighting
# for the dossier, where the native shader already handles cropping and fade.
const NATIVE_ART = {48:"air_defence",75:"excavator"}
var native_icons := {}

func native_icon(id):
    if not native_icons.has(id):
        var path = "res://Assets/UI/cards/blue/"+NATIVE_ART[id]+".png"
        if not ResourceLoader.exists(path): return null
        native_icons[id] = _camouflage(load(path))
    return native_icons[id]

func _camouflage(source: Texture2D):
    if not source: return null
    var image = source.get_image()
    if not image or image.is_empty(): return null
    image = image.duplicate()
    if image.is_compressed() and image.decompress()!=OK: return null
    image.clear_mipmaps()
    image.convert(Image.FORMAT_RGBA8)
    var bounds = image.get_used_rect()
    if not bounds.has_area(): return null
    for y in range(bounds.position.y,bounds.end.y):
        var v = y*17.0/image.get_height()
        for x in range(bounds.position.x,bounds.end.x):
            var c = image.get_pixel(x,y)
            if c.a==0: continue
            var u = x*23.0/image.get_width()
            var field = sin(v+1.6*sin(u)) + .68*cos(1.6*u-v) + .36*sin(3.1*v+u)
            var tint = Color("899f6b") if field<.62 else Color("9c6e52")
            if field<-.81: tint = Color("424542")
            var light = c.r*.30+c.g*.58+c.b*.12
            image.set_pixel(x,y,Color(light*tint.r,light*tint.g,light*tint.b,c.a))
    image.generate_mipmaps()
    return ImageTexture.create_from_image(image)

func _card(c,undo := false):
    var pic = c.get("_image")
    if not saved.has(c):
        saved[c] = [c.get("label"),c.get("texture"),c.tooltip_text,pic.texture if pic is TextureRect else null]
    var old = saved[c]
    if c.get("tool")==LEO_TOOL:
        c.label = old[0] if undo else LEO
        c.tooltip_text = old[2] if undo or LEO in old[2] else old[2].replace("2A7V",LEO)
        if c.get("_face") is CanvasItem:
            c._face.queue_redraw()
        c.queue_redraw()
        return
    var tip: String = TITLE+"\n"+INFO
    if c.get("why") is String and not c.why.is_empty():
        tip += "\n"+c.why
    if c.get("label") is String:
        c.label = old[0] if undo else TITLE.to_upper()
    if icon:
        if "texture" in c:
            c.texture = old[1] if undo else icon
        if pic is TextureRect:
            pic.texture = old[3] if undo else icon
    c.tooltip_text = old[2] if undo else tip
    if c.get("_face") is CanvasItem:
        c._face.queue_redraw()
    c.queue_redraw()

func _clear_selection():
    if is_instance_valid(dossier_card) and dossier_card.get("vm") is Dictionary and dossier_card.vm.has("_bw_vehicle"):
        dossier_card.show_hull(original)
    dossier_card = null
    original = {}
    if is_instance_valid(overlay):
        overlay.hide()

func restore():
    _clear_selection()
    if is_instance_valid(overlay):
        overlay.queue_free()
    overlay = null
    for c in saved:
        if is_instance_valid(c) and c.get("tool") in [tool_id,LEO_TOOL]:
            _card(c,true)
    saved.clear()
    game = null

func _row(word: String, amount: int, capacity: int, changing: bool, arm):
    return {"word":word,"arm":arm,"frac":clampf(float(amount)/maxi(capacity,1),0,1),"changing":changing}

func _milan_seconds(v) -> int:
    if not v.hull_ammo or v.hull_ammo.tows <= 0:
        return 0
    # HullReadout also supplies the replicated timer on multiplayer clients.
    return ceili(maxf(0.0,HullReadout.guns(v).tow))

# The 20 mm cannon can still fire, so there may be no native wait message.
# Reuse the native mark when present and leave unrelated order feedback alone.
func refresh_milan_marks(rigs: Dictionary, marks: Dictionary, cmd):
    var active := {}
    for id in rigs:
        var rig = rigs[id]
        var v = rig.source
        if not rig.get("tuned",false) or not is_instance_valid(v) or v.dead:
            continue
        if not is_instance_valid(cmd) or cmd.spectating or v.team != cmd.team or v.force != cmd.force:
            continue
        var seconds := _milan_seconds(v)
        if seconds <= 0:
            continue
        var entry = marks.get(id)
        if entry == null:
            entry = milan_marks.get(id)
            if entry == null:
                entry = [weakref(v),"",0.0]
        elif not entry is Array or entry.size()<3 or not entry[1].begins_with("RELOADING "):
            continue
        entry[1] = "RELOADING %d s" % seconds
        entry[2] = 0.0
        marks[id] = entry
        active[id] = entry
    # Never erase a newer order that replaced our countdown.
    for id in milan_marks:
        if not active.has(id) and is_same(marks.get(id),milan_marks[id]) and marks[id][1].begins_with("RELOADING "):
            marks.erase(id)
    milan_marks = active

# The native HUD can replace the full view model every frame.
func refresh_selection(rigs: Dictionary):
    if not is_instance_valid(game) or not is_instance_valid(game.get("command")):
        _clear_selection()
        return
    var cmd = game.command
    var d = cmd.get("_dossier")
    var selected = cmd.get("selected_vehicles")
    if not selected is Array or selected.size()!=1 or not is_instance_valid(selected[0]):
        _clear_selection()
        return
    var v = selected[0]
    var id: int = v.get_instance_id()
    var leopard: bool = v.get("kind")==LEO_KIND
    if (not leopard and not rigs.has(id)) or v.get("dead"):
        _clear_selection()
        return
    var card = d.get("_hull_card") if is_instance_valid(d) else null
    if not (is_instance_valid(card) and d.get("_hulls") is Array and d._hulls.size()==1 and d._hulls[0]==v and card.get("vm") is Dictionary and card.has_method("show_hull") and card.is_visible_in_tree()):
        card = null
    if dossier_card != card:
        _clear_selection()
    var vm: Dictionary = card.vm if card else {}
    if leopard:
        if is_instance_valid(overlay):
            overlay.hide()
        if card and not vm.is_empty() and vm.get("name")!=LEO:
            dossier_card = card
            if not vm.has("_bw_vehicle"):
                original = vm
            vm = vm.duplicate()
            vm["_bw_vehicle"] = id
            vm.name = LEO
            card.show_hull(vm)
        return
    var rows := []
    var a = v.get("hull_ammo")
    if rigs[id].get("tuned",false) and is_instance_valid(a):
        # Always read native rows, preserve the game-owned crate count and fill animation.
        var native: Dictionary = original if vm.has("_bw_vehicle") else vm
        var arms = native.get("arms",[])
        if not arms is Array:
            arms = []
        var belt = arms[0].get("arm",0) if arms.size()>0 and arms[0] is Dictionary else 0
        var crates := {}
        for entry in arms:
            if not entry is Dictionary:
                continue
            var label := str(entry.get("word","")).to_upper()
            if "CRATE" in label or "KISTE" in label or (entry.get("arm")==2 and entry.get("look")==0 and arms.size()==6 and is_same(entry,arms[4])):
                crates = entry
                break
        if crates.has("n") and crates.has("max"):
            var stock := [id,crates.n,crates.max]
            if stock != last_stock:
                last_stock = stock
                print("[Marder] Crates ",id,": ",crates.n,"/",crates.max)
        rows.append(_row("20 mm  %d + %d"%[v._mg_belt,a.stow],v._mg_belt,a.belt_size(v.kind),v._mg_reload>0,belt))
        rows.append(_row("MG3  %d + %d"%[v.bw_belt,v.bw_spare],v.bw_belt,200,v.bw_belt==0 and v.bw_rest>0,belt))
        var seconds := _milan_seconds(v)
        var milan := "MILAN  %d s" % seconds if seconds > 0 else "MILAN"
        rows.append({"word":milan,"arm":2,"n":a.tows,"max":a.tows_max,"look":0,"fill":0.0})
        if not crates.is_empty():
            rows.append(crates)
    if card:
        if is_instance_valid(overlay):
            overlay.hide()
        if vm.is_empty():
            return
        if not vm.has("_bw_vehicle"):
            original = vm
        elif vm._bw_vehicle == id and vm.get("arms")==rows and vm.get("name")==TITLE and (not icon or vm.get("photo")==icon):
            return
        dossier_card = card
        vm = vm.duplicate()
        vm["_bw_vehicle"] = id
        vm.name = TITLE
        vm.notes = INFO
        if icon:
            vm.photo = icon
        if not rows.is_empty():
            vm.arms = rows
        card.show_hull(vm)
    elif not rows.is_empty() and cmd is Node and cmd.is_inside_tree():
        if not is_instance_valid(overlay):
            overlay = Label.new()
            overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
            var bg := StyleBoxFlat.new()
            bg.bg_color = Color(0.06,0.08,0.09,0.88)
            bg.set_corner_radius_all(5)
            bg.set_content_margin_all(9)
            overlay.add_theme_stylebox_override("normal",bg)
            cmd.add_child(overlay)
            overlay.set_anchors_preset(Control.PRESET_CENTER_TOP)
            overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
            overlay.offset_top = 54
        overlay.text = TITLE+"   |   "+rows[0].word+"   |   "+rows[1].word+"   |   "+rows[2].word+"  %d/%d"%[rows[2].n,rows[2].max]
        if rows.size()>3:
            overlay.text += "   |   "+str(rows[3].word)+"  %d/%d"%[rows[3].get("n",0),rows[3].get("max",0)]
        overlay.show()

extends RefCounted

const LEO = "Leopard 2A7V"
const LEO_TOOL = 34
const LEO_HULL = 6
const LEO_KIND = 7
const TITLE = "Marder 1A3"
const INFO = "Schützenpanzer der Bundeswehr für den Infanterietransport. 20-mm-Kanone, koaxiales MG3 und MILAN zur Panzerabwehr."
var game
var tool_id: int
var icon: Texture2D
var leo_icon: Texture2D
var saved := {}
var dossier_card
var original := {}
var last_stock := []
var overlay: Label
var milan_marks := {}

var figures
var mark: Texture2D
var mark_owner
var mark_cache
var old_marks := {}

func _restore_marks():
    if mark_cache is Dictionary:
        for key in old_marks:
            if mark_cache.get(key)==mark:
                mark_cache[key]=old_marks[key]
        if is_instance_valid(mark_owner):
            mark_owner.set("_baked_for",0.0)
    old_marks.clear()
    mark_cache=null
    mark_owner=null

func _sync_marks(cmd):
    if not figures or not mark or not is_instance_valid(cmd):
        _restore_marks()
        return
    var cache=figures.figure_cache()
    if not cache is Dictionary:
        _restore_marks()
        return
    if not is_same(cache,mark_cache):
        _restore_marks()
        figures.prepare_figure()
        mark_cache=figures.figure_cache()
    var owner_node=cmd.get("_unit_marks")
    var dirty=mark_owner!=owner_node
    mark_owner=owner_node
    var key=figures.figure_key()
    if mark_cache.has(key) and mark_cache[key]!=mark:
        old_marks[key]=mark_cache[key]
        mark_cache[key]=mark
        dirty=true
    if dirty and is_instance_valid(mark_owner):
        mark_owner.set("_baked_for",0.0)

func setup(folder: String, tool: int, bridge=null):
    figures=bridge
    var side := Image.load_from_file(folder.path_join("Marder-Mark.png"))
    if side and not side.is_empty():
        side.generate_mipmaps()
        mark=ImageTexture.create_from_image(side)
    tool_id = tool
    var image := Image.load_from_file(folder.path_join("Marder-Icon.png"))
    if image and not image.is_empty():
        image.generate_mipmaps()
        icon = ImageTexture.create_from_image(image)
    var tank := Image.load_from_file(folder.path_join("Leopard-Icon.png"))
    if tank and not tank.is_empty():
        tank.resize(560,332,Image.INTERPOLATE_LANCZOS)
        var frame := Image.create_empty(600,360,false,Image.FORMAT_RGBA8)
        tank.convert(Image.FORMAT_RGBA8)
        frame.blit_rect(tank,Rect2i(0,0,560,332),Vector2i(20,14))
        frame.generate_mipmaps()
        leo_icon = ImageTexture.create_from_image(frame)

func bind_game(g):
    if game != g:
        restore()
        game = g

# Deployment runs before Game.command exists. Its cards own both the
# thumbnail and a separate cached texture on the child that paints it.
var deployment_cards := {}
var headings := {}
var west_id := 0
var bundle
var painted := {}
var paints := {}
var menu_icons := {}
var gepard_labels := {}
var rts_materials := {}
var rts_shaders := {}
const GEPARD_TOOL = 48
const DIGGER_TOOL = 75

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

func _remember_menu_card(c,current):
    if not menu_icons.has(c) or not is_same(c.card,menu_icons[c].copy):
        var copy = c.card.duplicate()
        menu_icons[c] = {"stock":c.card,"copy":copy,"tex":c.tex,"pic":c._pic.tex,"tip":c.tooltip_text}
        c.card = copy
    current[c] = true

# The army picker paints a separate child, unlike the RTS TextureRects.
func _sandbox_art(c, current, in_menu):
    if not is_instance_valid(bundle): return
    var tool = c.card.get("tool")
    var vehicle = c.card.get("vehicle",false)
    if not vehicle:
        var infantry = bundle.get_node_or_null("Mod_bundeswehr_infanterie")
        if not is_instance_valid(infantry) or not infantry.is_processing(): return
        var source = c.tex
        if menu_icons.has(c) and is_same(c.card,menu_icons[c].copy):
            source = menu_icons[c].tex
        var icon_tex = infantry.card_icon(source)
        if icon_tex:
            _remember_menu_card(c,current)
            if c.tex!=icon_tex or c._pic.tex!=icon_tex:
                c.tex = icon_tex
                c._pic.tex = icon_tex
                c._pic.queue_redraw()
                c.queue_redraw()
            return
    if vehicle and tool in [18,23]:
        if not in_menu: return # In battle the vehicle modules own these tiles.
        var part = bundle.get_node_or_null("Mod_bundeswehr_pzh2000_test" if tool==18 else "Mod_bundeswehr_tiger")
        if not is_instance_valid(part): return
        var image = part.photo if tool==18 else part.icon
        if not image: return
        var title = part.SHOP_NAME if tool==18 else part.TITLE.to_upper()
        _remember_menu_card(c,current)
        if c.card.name!=title or c.tex!=image or c._pic.tex!=image:
            c.card.name = title
            c.tooltip_text = part.TITLE if tool==18 else part.TOOLTIP
            c.tex = image
            c._pic.tex = image
            c._pic.queue_redraw()
            c.queue_redraw()
        return
    if vehicle and tool not in [GEPARD_TOOL,DIGGER_TOOL]: return
    if vehicle:
        _remember_menu_card(c,current)
        if tool==GEPARD_TOOL and c.card.name!="GEPARD":
            c.card.name = "GEPARD"
            c.tooltip_text = c.tooltip_text.replace("FLAKPANZER","GEPARD")
            c.queue_redraw()
        var photo = native_icon(tool)
        if photo:
            if c.tex!=photo or c._pic.tex!=photo:
                c.tex = photo
                c._pic.tex = photo
                c._pic.queue_redraw()
                c.queue_redraw()
            return
    _paint_picture(c._pic,vehicle,current)

func _paint_picture(pic,vehicle,current):
    if not is_instance_valid(bundle): return
    var infantry = bundle.get_node_or_null("Mod_bundeswehr_infanterie")
    if not is_instance_valid(infantry) or (not vehicle and not infantry.is_processing()): return
    if pic.material and pic.material!=painted.get(pic): return
    if not paints.has(vehicle):
        var shader = Shader.new()
        shader.code = FileAccess.get_file_as_string(infantry.api.mod_dir.path_join("karten.gdshader"))
        var mat = ShaderMaterial.new()
        mat.shader = shader
        if not infantry.west_map:
            infantry.west_map = infantry._texture("West.dxt1",1024,873840,1280)
        mat.set_shader_parameter("pattern",infantry.west_map)
        mat.set_shader_parameter("vehicle",vehicle)
        mat.set_shader_parameter("sandbox",true)
        paints[vehicle] = mat
    current[pic] = true
    painted[pic] = paints[vehicle]
    if pic.material!=paints[vehicle]: pic.material = paints[vehicle]

func _gepard_label(c, title):
    if c.label == title: return
    c.label = title
    if c.get("_face") is CanvasItem: c._face.queue_redraw()
    c.queue_redraw()

# ProductionCard drives pick, lift and clipping on its own ShaderMaterial.
# Keep that material and replace only its shader, never the shared shader's code.
const RTS_PAINT = """
    vec2 bw_pos = UV * vec2(23.0,17.0);
    float bw_field = sin(bw_pos.y + 1.6*sin(bw_pos.x))
        + 0.68*cos(1.6*bw_pos.x - bw_pos.y) + 0.36*sin(3.1*bw_pos.y + bw_pos.x);
    vec3 bw_tint = mix(vec3(0.57,0.72,0.45), vec3(0.69,0.46,0.32), smoothstep(0.59,0.65,bw_field));
    bw_tint = mix(vec3(0.26,0.27,0.26),bw_tint,smoothstep(-0.84,-0.78,bw_field));
    float bw_lum = dot(c.rgb,vec3(0.30,0.58,0.12));
    c.rgb = mix(c.rgb,bw_lum*bw_tint,smoothstep(0.04,0.19,bw_lum));
"""

func _paint_rts(pic, current):
    var mat = pic.material
    if not mat:
        _paint_picture(pic,true,current)
        return
    if not mat is ShaderMaterial or not mat.shader: return
    if rts_materials.has(mat) and mat.shader==rts_materials[mat][1]:
        current[mat] = true
        return
    var source = mat.shader
    if not rts_shaders.has(source):
        const START = "vec4 c = COLOR;"
        if not START in source.code or not "uniform float pick" in source.code: return
        var shader = Shader.new()
        var code = source.code.replace(START,START+RTS_PAINT)
        # Keep the camouflage legible even while the tile is unselected.
        shader.code = code.replace("0.28 + pick * 0.72","0.85 + pick * 0.15")
        rts_shaders[source] = shader
    rts_materials[mat] = [source,rts_shaders[source]]
    mat.shader = rts_shaders[source]
    current[mat] = true

func _rts_art(grid, current):
    for c in grid.get_children():
        if not c is Control or c.get("tool") not in [GEPARD_TOOL,DIGGER_TOOL]: continue
        if c.get("_image") is TextureRect:
            _paint_rts(c._image,current)
        if c.tool!=GEPARD_TOOL or not c.get("label") is String: continue
        if not gepard_labels.has(c) or c.label!="GEPARD":
            gepard_labels[c] = c.label
        current[c] = true
        _gepard_label(c,"GEPARD")

func _release_art(current):
    for mat in rts_materials.keys():
        if current.has(mat): continue
        var pair = rts_materials[mat]
        if mat.shader==pair[1]: mat.shader = pair[0]
        rts_materials.erase(mat)
    for c in gepard_labels.keys():
        if current.has(c): continue
        if is_instance_valid(c) and c.get("label")=="GEPARD":
            _gepard_label(c,gepard_labels[c])
        gepard_labels.erase(c)
    for pic in painted.keys():
        if current.has(pic): continue
        if is_instance_valid(pic) and pic.material==painted[pic]: pic.material = null
        painted.erase(pic)
    for c in menu_icons.keys():
        if current.has(c): continue
        var old = menu_icons[c]
        menu_icons.erase(c)
        if not is_instance_valid(c) or not is_same(c.get("card"),old.copy): continue
        c.card = old.stock
        c.tooltip_text = old.tip
        c.tex = old.tex
        if is_instance_valid(c.get("_pic")):
            c._pic.tex = old.pic
            c._pic.queue_redraw()
        c.queue_redraw()

func _deployment_card(c: Control):
    if not deployment_cards.has(c):
        deployment_cards[c] = [c.card,c.tex,c._pic.tex,c.tooltip_text]
        c.card = c.card.duplicate()
    if c.card.get("tool")==LEO_TOOL:
        if leo_icon and (c.tex!=leo_icon or c._pic.tex!=leo_icon):
            c.tex = leo_icon
            c._pic.tex = leo_icon
            c._pic.queue_redraw()
            c.queue_redraw()
        if c.card.get("name")!=LEO:
            c.card.name = LEO
            c.tooltip_text = c.tooltip_text.replace("2A7V",LEO) if "2A7V" in c.tooltip_text and not LEO in c.tooltip_text else LEO
            c.queue_redraw()
        return
    if c.card.get("name") == TITLE.to_upper() and c.tex == icon and c._pic.tex == icon:
        return
    c.card.name = TITLE.to_upper()
    c.tooltip_text = TITLE+"\n"+INFO
    if icon:
        c.tex = icon
        c._pic.tex = icon
    c._pic.queue_redraw()
    c.queue_redraw()

func _release_card(c):
    var old = deployment_cards[c]
    deployment_cards.erase(c)
    if not is_instance_valid(c) or not c.get("card") is Dictionary:
        return
    var is_leo: bool = c.card.get("tool")==LEO_TOOL and c.card.get("name")==LEO
    if not is_leo and (c.card.get("tool") != tool_id or c.card.get("name") != TITLE.to_upper()):
        return
    c.card = old[0]
    c.tex = old[1]
    c.tooltip_text = old[3]
    if is_instance_valid(c.get("_pic")):
        c._pic.tex = old[2]
        c._pic.queue_redraw()
    c.queue_redraw()

# The faction headings are painted by the game, with no Label node.
# Draw inside the original control so its click targets remain intact.
func _paint_west(panel: Control, ink: Node2D):
    if not is_instance_valid(game) or not is_instance_valid(game.get("sandbox")):
        return
    var sb = game.sandbox
    var cfg = game.get("cfg")
    if not is_instance_valid(cfg) or not cfg.get("factions") is Array:
        return
    var factions: Array = cfg.factions
    if panel == sb.get("_tray") and panel.get("_sides") is Array:
        for entry in panel._sides:
            var side: int = entry[0]
            if side>=0 and side<factions.size() and factions[side]==west_id:
                var rect: Rect2 = entry[1]
                var width := 126.0 if panel._sides.size()==1 else rect.size.x
                _heading(ink,Rect2(rect.position,Vector2(width,rect.size.y)),side==sb.side)
    elif panel == sb.get("_bar") and panel.get("_spans") is Array:
        for i in mini(panel._spans.size(),factions.size()):
            if factions[i]!=west_id:
                continue
            var span: Vector2 = panel._spans[i]
            var width := 126.0
            if i+1<panel._spans.size():
                width = minf(width,panel._spans[i+1].x-span.x-6.0)
            _heading(ink,Rect2(span.x-5,11,width,31),i==sb.side)

func _heading(panel: Node2D, rect: Rect2, active: bool):
    var font := ThemeDB.fallback_font
    var color := Color.WHITE if active else Color("b3bac1")
    var label := "BUNDESWEHR" if rect.size.x>=92 else "BW"
    var size := 14
    while size>10 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>rect.size.x-10:
        size -= 1
    panel.draw_rect(rect,Color("1c232b"))
    var origin := rect.position+Vector2(5,rect.size.y*0.5+size*0.35)
    panel.draw_string(font,origin,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)
    if active:
        panel.draw_rect(Rect2(rect.position.x+5,rect.end.y-4,rect.size.x-10,2),Color("4899df"))

func _deployment():
    var sb = game.get("sandbox")
    var tray = sb.get("_tray") if is_instance_valid(sb) else null
    var bar = sb.get("_bar") if is_instance_valid(sb) else null
    var current := {}
    if is_instance_valid(tray) and tray.get("_faction")==west_id and tray.get("_cards") is Array:
        _patch_row(tray._cards,current)
    var cmd = game.get("command")
    var sidebar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
    if is_instance_valid(sidebar) and sidebar.get("_grid") is Node and figures and figures.west_sidebar(cmd):
        _rts_art(sidebar._grid,current)
    _sync_panels(current,[tray,bar],_paint_west)

func _patch_row(cards: Array,current: Dictionary,in_menu=false):
    for c in cards:
        if not is_instance_valid(c) or not c is Control or not c.get("card") is Dictionary or not is_instance_valid(c.get("_pic")): continue
        if (c.card.get("tool")==tool_id or (c.card.get("tool")==LEO_TOOL and c.card.get("hull")==LEO_HULL)) and c.card.get("vehicle",false):
            current[c] = true
            _deployment_card(c)
        else:
            _sandbox_art(c,current,in_menu)

func _sync_panels(current: Dictionary,panels: Array,paint: Callable):
    _release_art(current)
    for c in deployment_cards.keys():
        if not current.has(c):
            _release_card(c)
    for panel in headings.keys():
        if not is_instance_valid(panel) or not is_instance_valid(headings[panel]) or not panels.has(panel):
            _disconnect_heading(panel)
    for panel in panels:
        if not is_instance_valid(panel) or not panel is Control:
            continue
        if not headings.has(panel):
            var ink := Node2D.new()
            ink.name = "BundeswehrHeading"
            panel.add_child(ink)
            ink.draw.connect(paint.bind(panel,ink))
            headings[panel] = ink
        headings[panel].queue_redraw()

func _disconnect_heading(panel):
    var ink = headings[panel]
    if is_instance_valid(ink):
        ink.hide()
        ink.queue_free()
    headings.erase(panel)

func _card(c,undo := false):
    var pic = c.get("_image")
    if not saved.has(c):
        saved[c] = [c.get("label"),c.get("texture"),c.tooltip_text,pic.texture if pic is TextureRect else null]
    var old = saved[c]
    if c.get("tool")==LEO_TOOL:
        if leo_icon:
            if "texture" in c:
                c.texture = old[1] if undo else leo_icon
            if pic is TextureRect:
                pic.texture = old[3] if undo else leo_icon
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
    _release_art({})
    rts_shaders.clear()
    _restore_marks()
    picker = null
    for panel in headings.keys():
        _disconnect_heading(panel)
    for c in deployment_cards.keys():
        _release_card(c)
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

func refresh(rigs: Dictionary):
    if not is_instance_valid(game):
        restore()
        return
    _deployment()
    _sync_marks(game.get("command"))
    if not is_instance_valid(game.get("command")):
        _clear_selection()
        return
    var cmd = game.command
    var bar = cmd.get("_rts_sidebar")
    if is_instance_valid(bar) and bar.get("_grid") is Node:
        for c in bar._grid.get_children():
            if c is Control and c.get("tool") in [tool_id,LEO_TOOL]:
                _card(c)
            else:
                saved.erase(c)
    refresh_selection(rigs)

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
        if card and not vm.is_empty() and (vm.get("name")!=LEO or (leo_icon and vm.get("photo")!=leo_icon)):
            dossier_card = card
            if not vm.has("_bw_vehicle"):
                original = vm
            vm = vm.duplicate()
            vm["_bw_vehicle"] = id
            vm.name = LEO
            if leo_icon:
                vm.photo = leo_icon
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

# The offline army picker is a menu page, not part of Game.command.
var picker

func army_menu(root: Node):
    if is_instance_valid(game):
        restore()
    var menu = root.get_node_or_null("Main/TesterMenu")
    if not is_instance_valid(menu) or (menu is CanvasItem and not menu.is_visible_in_tree()):
        if is_instance_valid(picker) or not deployment_cards.is_empty() or not headings.is_empty():
            restore()
        return
    if not is_instance_valid(picker) or not menu.is_ancestor_of(picker):
        picker = menu.find_child("AutoBattler",true,false)
    if not is_instance_valid(picker) or not picker.is_visible_in_tree() or picker.get("lobby_mode") or picker.get("_net_role") or not is_instance_valid(picker.get("battle")):
        _sync_panels({},[],_paint_picker)
        return
    var current := {}
    var factions = picker.battle.get("factions")
    var rows = picker.get("_cards")
    if factions is Array and rows is Array:
        for i in mini(factions.size(),rows.size()):
            if factions[i]==west_id and rows[i] is Array:
                _patch_row(rows[i],current,true)
    var tabs = picker.get("_tabs")
    _sync_panels(current,tabs if tabs is Array else [],_paint_picker)

func _paint_picker(tab: Control, ink: Node2D):
    if not is_instance_valid(picker) or not is_instance_valid(picker.get("battle")) or not tab.has_method("_spans"):
        return
    var spans = tab._spans()
    var side = tab.get("side")
    var factions = picker.battle.get("factions")
    if not side is int or not factions is Array or side<0 or side>=factions.size() or spans.size()<2:
        return
    var active: bool = factions[side]==west_id
    var width := float(spans[1].x)-6.0
    var color := Color.WHITE if active or tab.get("_hot")==west_id else Color("9399a1")
    ink.draw_rect(Rect2(-2,1,width+2,tab.size.y-2),Color("101112"))
    var font := ThemeDB.fallback_font
    var label := "BUNDESWEHR"
    var scale_x := minf(1.0,width/font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)
    ink.draw_set_transform(Vector2.ZERO,0,Vector2(scale_x,1))
    ink.draw_string(font,Vector2(0,tab.size.y*0.5+4),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)
    ink.draw_set_transform(Vector2.ZERO)
    if active:
        ink.draw_rect(Rect2(0,tab.size.y-5,width,2),Color("4899df"))

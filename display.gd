extends RefCounted

const TITLE = "Marder 1A3"
const INFO = "Schützenpanzer der Bundeswehr für den Infanterietransport. 20-mm-Kanone, koaxiales MG3 und MILAN zur Panzerabwehr."
var game
var tool_id: int
var icon: Texture2D
var saved := {}
var dossier_card
var original := {}
var overlay: Label

func setup(folder: String, tool: int):
    tool_id = tool
    var image := Image.load_from_file(folder.path_join("Marder-Icon.png"))
    if image and not image.is_empty():
        image.generate_mipmaps()
        icon = ImageTexture.create_from_image(image)

func bind_game(g):
    if game != g:
        restore()
        game = g

func _card(c,undo := false):
    var pic = c.get("_image")
    if not saved.has(c):
        saved[c] = [c.get("label"),c.get("texture"),c.tooltip_text,pic.texture if pic is TextureRect else null]
    var old = saved[c]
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
        if is_instance_valid(c) and c.get("tool") == tool_id:
            _card(c,true)
    saved.clear()
    game = null

func _row(word: String, amount: int, capacity: int, changing: bool, arm):
    return {"word":word,"arm":arm,"frac":clampf(float(amount)/maxi(capacity,1),0,1),"changing":changing}

func refresh(rigs: Dictionary):
    if not is_instance_valid(game) or not is_instance_valid(game.get("command")):
        restore()
        return
    var cmd = game.command
    var bar = cmd.get("_rts_sidebar")
    if is_instance_valid(bar) and bar.get("_grid") is Node:
        for c in bar._grid.get_children():
            if c is Control and c.get("tool") == tool_id:
                _card(c)
            else:
                saved.erase(c)
    var d = cmd.get("_dossier")
    var selected = cmd.get("selected_vehicles")
    if not selected is Array or selected.size()!=1 or not is_instance_valid(selected[0]):
        _clear_selection()
        return
    var v = selected[0]
    var id: int = v.get_instance_id()
    if not rigs.has(id) or v.get("dead"):
        _clear_selection()
        return
    var card = d.get("_hull_card") if is_instance_valid(d) else null
    if not (is_instance_valid(card) and d.get("_hulls") is Array and d._hulls.size()==1 and d._hulls[0]==v and card.get("vm") is Dictionary and card.has_method("show_hull") and card.is_visible_in_tree()):
        card = null
    if dossier_card != card:
        _clear_selection()
    var vm: Dictionary = card.vm if card else {}
    var rows := []
    var a = v.get("hull_ammo")
    if rigs[id].get("tuned",false) and is_instance_valid(a):
        var arms = vm.get("arms",[])
        var belt = arms[0].get("arm",0) if arms is Array and arms.size()>0 and arms[0] is Dictionary else 0
        var missile = arms[-1].get("arm",belt) if arms is Array and arms.size()>1 and arms[-1] is Dictionary else belt
        rows.append(_row("20 mm  %d + %d"%[v._mg_belt,a.stow],v._mg_belt,a.belt_size(v.kind),v._mg_reload>0,belt))
        rows.append(_row("MG3  %d + %d"%[v.bw_belt,v.bw_spare],v.bw_belt,200,v.bw_belt==0 and v.bw_rest>0,belt))
        rows.append(_row("MILAN  %d/%d"%[a.tows,a.tows_max],a.tows,a.tows_max,v._tow_t>0,missile))
    if card:
        if is_instance_valid(overlay):
            overlay.hide()
        if vm.is_empty():
            return
        if not vm.has("_bw_vehicle"):
            original = vm
        elif vm._bw_vehicle == id and vm.get("arms")==rows and vm.get("name")==TITLE:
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
        overlay.text = TITLE+"   |   "+rows[0].word+"   |   "+rows[1].word+"   |   "+rows[2].word
        overlay.show()

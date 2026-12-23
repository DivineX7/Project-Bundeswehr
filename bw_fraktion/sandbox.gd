extends RefCounted

# A sandbox side keeps its normal BLUE roster and counters. Only the
# displayed card dictionaries are copied, never the game's shared card data.
const BLUE = Faction.Kind.BLUE
const RIFLE = CommandLayer.Tool.RIFLEMAN
const IFV = CommandLayer.Tool.BRADLEY
const INK = Color("101112")
const DIM = Color("9399a1")
const ACCENT = Color("a7db9e")

var api
var picker
var tabs := {}
var chosen := []
var pending := []
var sides := []
var edited := {}
var headings := {}
var icon
var fleet
var cloth
var air_defence_art := {}
var display
var battle
var network
var lobby_edit := false
var wiesel
var infantry
var counts={}

func setup(service):
    api=service
    var picker_script=api.load_script("components/wiesel/sandbox.gd")
    if picker_script:
        wiesel=picker_script.new()
        wiesel.setup(api)
    var squads=api.load_script("components/infanterie/sandbox_gruppen.gd")
    if squads:
        infantry=squads.new()
        infantry.setup(api)
    var library=api.load_script("fleet_cards.gd")
    if library:
        fleet=library.new()
        fleet.setup(api)

func _assets():
    if display:return
    var folder=api.mod_dir.path_join("components")
    var armor=folder.path_join("marder_test")
    var inf=folder.path_join("infanterie")
    var painter=api.load_script(armor.path_join("display.gd"))
    var uniforms=api.load_script(inf.path_join("karten.gd"))
    if not painter or not uniforms:return
    display=painter.new()
    cloth=uniforms.new()
    cloth.setup(inf)
    icon=api.load_texture(armor.path_join("Marder-Icon.png"))

func _button(text: String, description: String, cover := false) -> Button:
    var b=Button.new()
    b.text=text
    b.tooltip_text=description
    b.mouse_filter=Control.MOUSE_FILTER_STOP
    b.focus_mode=Control.FOCUS_NONE
    b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    b.add_theme_font_size_override("font_size",15)
    b.add_theme_color_override("font_color",DIM)
    b.add_theme_color_override("font_hover_color",Color.WHITE)
    b.add_theme_color_override("font_pressed_color",ACCENT)
    for style in ["normal","hover","pressed","hover_pressed","focus"]:
        var box=StyleBoxFlat.new()
        box.bg_color=INK if cover else Color.TRANSPARENT
        b.add_theme_stylebox_override(style,box)
    return b

func _attach(t):
    var side=t.side
    var bw=_button("BUNDESWEHR","Bundeswehr mit G36, Marder, Fuchs, Patria und Luftunterstützung.")
    bw.name="Bundeswehr"
    t.add_child(bw)
    bw.pressed.connect(_choose.bind(side))
    var line=ColorRect.new()
    line.mouse_filter=Control.MOUSE_FILTER_IGNORE
    line.color=ACCENT
    bw.add_child(line)
    # Match the native BLUE tab even while its selected highlight is covered.
    var west=_button("BLUE","BLUE",true)
    west.name="WestOriginal"
    west.alignment=HORIZONTAL_ALIGNMENT_LEFT
    t.add_child(west)
    west.pressed.connect(_west.bind(side))
    t.gui_input.connect(_native_input.bind(t))
    tabs[t]={"bw":bw,"west":west,"line":line,"on":null}

func _layout(t):
    var entry=tabs[t]
    var spans=t._spans()
    if spans.size()<3:return
    var left=roundf(spans[-1].x+spans[-1].y+26)
    var width=minf(142.0,t.size.x-left)
    entry.bw.position=Vector2(left,0)
    entry.bw.size=Vector2(maxf(width,1),t.size.y)
    entry.line.position=Vector2(7,t.size.y-5)
    entry.line.size=Vector2(maxf(width-14,0),2)
    entry.west.position=Vector2(spans[0].x,0)
    entry.west.size=Vector2(spans[0].y+8,t.size.y)
    var selected=chosen.has(t.side)
    if entry.on!=selected:
        entry.on=selected
        entry.west.visible=selected
        entry.line.visible=selected
        entry.bw.add_theme_color_override("font_color",ACCENT if selected else DIM)

func _native_input(e,t):
    if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and t._at(e.position)>=0:
        _west(t.side)

func _choose(side):
    if not is_instance_valid(picker) or not picker.is_visible_in_tree():return
    if network and not network.sandbox_host(lobby_edit):return
    if picker.battle.factions[side]!=BLUE:
        picker.set_faction(side,BLUE)
    if picker.battle.factions[side]==BLUE and not chosen.has(side):
        chosen.append(side)
    _picker_view()

func _west(side):
    chosen.erase(side)
    if infantry and infantry.pages.has(side):
        infantry.pages[side].release(true)
        infantry.pages.erase(side)
    _picker_view()

func _start(_spectate):
    pending.clear()
    if not is_instance_valid(picker) or not battle:return
    var mask=0
    for side in chosen:
        if side<battle.factions.size() and battle.factions[side]==BLUE:
            if network:mask|=1<<side
            elif not api.is_online_mp():pending.append(side)
    counts=wiesel.counts() if wiesel and wiesel.picker==picker else {}
    if infantry:counts["groups"]=infantry.counts(picker)
    if network:network.save_sandbox(lobby_edit,mask,counts)

func menu_tick(g,allowed,mp):
    var m=g.get("tester_menu")
    if not allowed:
        close()
        return
    if not is_instance_valid(m) or not m.visible:
        _leave_picker()
        return
    if not is_instance_valid(picker):
        if battle!=null:_leave_picker()
        if not m.get("_on_auto"):return
        picker=m.find_child("AutoBattler",true,false)
    if not is_instance_valid(picker):return
    if not picker.is_visible_in_tree() or not picker.battle:
        _leave_picker()
        return
    var online=picker.lobby_mode or picker._net_role or api.is_online_mp()
    if online and (not mp or not mp.sandbox_host(picker.lobby_mode)):
        _leave_picker()
        return
    var context=mp if online else null
    if battle!=picker.battle or network!=context or lobby_edit!=picker.lobby_mode:
        chosen.clear()
        pending.clear()
        battle=picker.battle
        network=context
        lobby_edit=picker.lobby_mode
        if network:
            var mask=network.room_mask if lobby_edit else network.direct_sandbox
            for side in [0,1]:
                if mask & (1<<side):chosen.append(side)
    if not picker.start_pressed.is_connected(_start):
        picker.start_pressed.connect(_start)
    _picker_view()

func _picker_view():
    if not is_instance_valid(picker):return
    for side in chosen.duplicate():
        if side>=picker.battle.factions.size() or picker.battle.factions[side]!=BLUE:
            chosen.erase(side)
    for t in picker._tabs:
        if not is_instance_valid(t) or not t.has_method("_spans"):continue
        if not tabs.has(t):_attach(t)
        _layout(t)
    for side in range(picker._cards.size()):_rocket_card(side,chosen.has(side))
    var keep={}
    for side in chosen:
        if side<picker._cards.size():_cards(picker._cards[side],keep)
    _restore_cards(keep)
    if wiesel:wiesel.refresh(picker,chosen)
    if infantry:infantry.refresh(picker,chosen,cloth,edited)
    for side in chosen:
        var row=picker._cards[side]
        if row.size()<2:continue
        var gap=maxf(0,row[1].position.x-row[0].position.x-row[0].size.x)
        var width=picker._tabs[side].size.x
        if infantry and infantry.pages.has(side):
            _fit_rows(row,false,infantry.pages[side].tiles.values(),width,gap)
        if wiesel and wiesel.pairs.has(side):
            _fit_rows(row,true,wiesel.pairs[side].tiles.values(),width,gap)

# The setup page reserves two rows for each category. Use the actual width
# of this side's tab, including for mirrored armies and window resizes.
func _fit_rows(row,vehicles,extra,width,gap):
    var tiles=row.filter(func(c):return c.card.vehicle==vehicles)
    if tiles.is_empty() or width<=0:return
    var origin=tiles[0].position
    var height=tiles[0].size.y
    tiles.append_array(extra)
    var cols=ceili(tiles.size()/2.0)
    var step=(width+gap)/cols
    for i in tiles.size():
        var x=roundf(i%cols*step)
        tiles[i].position=origin+Vector2(x,floori(float(i)/cols)*(height+gap))
        tiles[i].size=Vector2(roundf((i%cols+1)*step)-x-gap,height)

# AutoBattle has a real, networked GRAD column. Ask the game to build
# that card only for this side. Restore the exact table before returning.
func _rocket_card(side,selected):
    if side>=picker._cards.size() or picker.battle.factions[side]!=BLUE:return
    var row=picker._cards[side]
    if row.is_empty():return
    var found=false
    for tile in row:
        if is_instance_valid(tile) and tile.card.get("tool")==CommandLayer.Tool.GRAD:
            found=true
            break
    if found==selected:return
    var stock=Faction.ROSTER[BLUE]
    if Vehicle.Kind.GRAD in stock:return
    if selected:
        var extended=stock.duplicate()
        extended.append(Vehicle.Kind.GRAD)
        Faction.ROSTER[BLUE]=extended
        picker._build_cards(side)
        Faction.ROSTER[BLUE]=stock
    else:
        var index=Army.hull_index(Vehicle.Kind.GRAD)
        if index>=0:picker.battle.armies[side].set_hulls(index,0)
        picker._build_cards(side)
    picker._refresh()
    picker._layout()

# The two- and four-person MANPADS entries share a stock picture of one pair.
func _troop_icon(c):
    var pair=cloth.icon(c.tex)
    if not pair or c.card.get("squad")!="air_defence" or c.card.get("men")!=4:return pair
    if air_defence_art.has(pair):return air_defence_art[pair]
    var img=pair.get_image()
    img.clear_mipmaps()
    var w=img.get_width()
    var h=img.get_height()
    var group=Image.create(w,h,false,Image.FORMAT_RGBA8)
    var cutout=img.get_region(img.get_used_rect())
    for front in [false,true]:
        var team=cutout.duplicate()
        var scale=0.86 if front else 0.73
        team.resize(roundi(team.get_width()*scale),roundi(team.get_height()*scale),Image.INTERPOLATE_LANCZOS)
        var center=Vector2(0.30,0.57) if front else Vector2(0.70,0.40)
        var pos=Vector2i(center*Vector2(w,h)-Vector2(team.get_size())*0.5)
        group.blend_rect(team,Rect2i(Vector2i.ZERO,team.get_size()),pos)
    group.generate_mipmaps()
    air_defence_art[pair]=ImageTexture.create_from_image(group)
    return air_defence_art[pair]

func _cards(row,keep):
    _assets()
    if not display:return
    for c in row:
        if not is_instance_valid(c) or not c.get("card") is Dictionary or not is_instance_valid(c.get("_pic")):continue
        var tool=c.card.get("tool")
        var vehicle=fleet and fleet.CARDS.has(tool)
        var infantry=not c.card.get("vehicle",true)
        if tool!=IFV and not infantry and not vehicle:continue
        keep[c]=true
        if not edited.has(c) or not is_same(c.card,edited[c].copy):
            var copy=c.card.duplicate()
            var tex=fleet.icon(tool) if vehicle else (icon if tool==IFV else _troop_icon(c))
            var title=c.card.name
            var tip=c.tooltip_text
            if vehicle:
                title=fleet.title(tool)
                tip=fleet.description(tool)
            elif tool==IFV:
                title="MARDER 1A3"
                tip="Marder 1A3 · 20 mm, MG3 und MILAN"
            elif tool==RIFLE:
                title="G36"
                tip="Gewehrschütze · G36 und Flecktarn"
            edited[c]={"base":c.card,"copy":copy,"tex":c.tex,"image":c._pic.tex,"tooltip":c.tooltip_text,"art":tex,"title":title,"tip":tip}
            c.card=copy
        var r=edited[c]
        if c.card.name==r.title and c.tooltip_text==r.tip and (not r.art or (c.tex==r.art and c._pic.tex==r.art)):continue
        c.card.name=r.title
        c.tooltip_text=r.tip
        if r.art:
            c.tex=r.art
            c._pic.tex=r.art
            c._pic.queue_redraw()
        c.queue_redraw()

func _restore_cards(keep):
    for c in edited.keys():
        if keep.has(c):continue
        var r=edited[c]
        edited.erase(c)
        if not is_instance_valid(c) or not is_same(c.card,r.copy):continue
        c.card=r.base
        c.tex=r.tex
        c.tooltip_text=r.tooltip
        if is_instance_valid(c._pic):
            c._pic.tex=r.image
            c._pic.queue_redraw()
        c.queue_redraw()

func _leave_picker():
    if infantry:infantry.close()
    if wiesel:wiesel.close()
    if is_instance_valid(picker) and picker.start_pressed.is_connected(_start):
        picker.start_pressed.disconnect(_start)
    for t in tabs:
        if is_instance_valid(t) and t.gui_input.is_connected(_native_input.bind(t)):
            t.gui_input.disconnect(_native_input.bind(t))
        for b in [tabs[t].bw,tabs[t].west]:
            if is_instance_valid(b):
                b.hide()
                b.queue_free()
    tabs.clear()
    _restore_cards({})
    chosen.clear()
    battle=null
    network=null
    lobby_edit=false
    picker=null

func begin_match(g):
    _leave_picker()
    sides.clear()
    for side in pending:
        if side<g.cfg.factions.size() and g.cfg.factions[side]==BLUE:sides.append(side)
    pending.clear()
    return sides

func deployment(g):
    var sb=g.get("sandbox")
    if not is_instance_valid(sb):return
    var tray=sb.get("_tray")
    _headings(sb,tray,sb.get("_bar"))
    var keep={}
    var panel
    if is_instance_valid(tray) and tray.get("_side")==sb.side and tray.get("_faction")==BLUE and tray.get("_cards") is Array:
        var own=sides.has(sb.side)
        _tray_rocket(tray,own)
        if own:
            _cards(tray._cards,keep)
            panel=tray
    if infantry:infantry.deploy(panel,cloth,edited)
    _jet(sb.get("_jet_card"),sides.has(sb.side))
    _restore_cards(keep)

var jet_chip
var jet_label
func _jet(chip,own):
    if is_instance_valid(jet_chip) and (chip!=jet_chip or not own):
        if jet_chip.get("word")=="TORNADO":
            jet_chip.word=jet_label
            jet_chip.queue_redraw()
        jet_chip=null
    if own and is_instance_valid(chip) and chip.get("word") is String and chip.word!="TORNADO":
        jet_chip=chip
        jet_label=chip.word
        chip.word="TORNADO"
        chip.queue_redraw()

func _tray_rocket(tray,own):
    if tray._cards.is_empty():return
    var rocket=tray._cards[-1].card.get("tool")==CommandLayer.Tool.GRAD
    if rocket==own:return
    var stock=Faction.ROSTER[BLUE]
    if Vehicle.Kind.GRAD in stock:return
    if own:
        var extended=stock.duplicate()
        extended.append(Vehicle.Kind.GRAD)
        Faction.ROSTER[BLUE]=extended
    tray._build()
    Faction.ROSTER[BLUE]=stock
    tray._layout()
    tray.queue_redraw()

# The sandbox draws faction names directly, including both BLUE labels
# in a mirror match. Overlay only the chosen side, leaving hit areas intact.
func _headings(sb,tray,bar):
    for panel in headings.keys():
        if not is_instance_valid(panel) or (panel!=tray and panel!=bar):
            _remove_heading(panel)
    for panel in [tray,bar]:
        if not is_instance_valid(panel) or not panel.is_visible_in_tree():continue
        if not headings.has(panel):
            var ink=Node2D.new()
            ink.name="BWSeite"
            panel.add_child(ink)
            ink.draw.connect(_paint.bind(panel,ink,sb))
            headings[panel]=ink
        headings[panel].queue_redraw()

func _paint(panel,ink,sb):
    if not display or not is_instance_valid(sb) or not is_instance_valid(panel):return
    if panel==sb._tray and panel.get("_sides") is Array:
        for entry in panel._sides:
            var i=entry[0]
            if not sides.has(i):continue
            var rect: Rect2=entry[1]
            if panel._sides.size()==1:rect.size.x=126
            display._heading(ink,rect,i==sb.side)
    elif panel==sb._bar and panel.get("_spans") is Array:
        for i in sides:
            if i>=panel._spans.size():continue
            var span: Vector2=panel._spans[i]
            var width=span.y+10
            if i+1<panel._spans.size():
                width=minf(width,panel._spans[i+1].x-span.x-6)
            display._heading(ink,Rect2(span.x-5,11,width,31),i==sb.side)

func _remove_heading(panel):
    var ink=headings[panel]
    headings.erase(panel)
    if is_instance_valid(ink):
        ink.hide()
        ink.queue_free()

func end_match():
    if infantry:infantry.clear_tray()
    _jet(null,false)
    for panel in headings.keys():_remove_heading(panel)
    pending.clear()
    sides.clear()
    _restore_cards({})

func close():
    _leave_picker()
    end_match()

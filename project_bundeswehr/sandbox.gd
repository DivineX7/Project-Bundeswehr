extends RefCounted

# A sandbox side keeps its normal BLUE roster and counters. Only the
# displayed card dictionaries are copied, never the game's shared card data.
const BLUE = Faction.Kind.BLUE
const RIFLE = CommandLayer.Tool.RIFLEMAN
const IFV = CommandLayer.Tool.BRADLEY
const DIM = Color("9399a1")
const ACCENT = Color("a7db9e")

# Draw the original three tabs with no stock faction highlighted when
# Bundeswehr is active. The real army stays BLUE for input and networking.
class ArmyTabs extends AutoBattlerPage._FactionTabs:
    var bundeswehr=false
    var neutral=AutoBattle.new()

    func _draw() -> void:
        if not bundeswehr:
            super._draw()
            return
        var battle=page.battle
        neutral.factions[side]=-1
        page.battle=neutral
        super._draw()
        page.battle=battle

var adapter
var api
var picker
var tabs := {}
var chosen := []
var initialized := []
var pending := []
var sides := []
var edited := {}
var icon
var marder_display
var fleet
var cloth
var air_defence_art := {}
var battle
var network
var lobby_edit := false
var wiesel
var infantry
var counts={}

func setup(service):
    api=service
    adapter=api.load_script("marder.gd").new()
    var picker_script=api.load_script("components/wiesel/sandbox.gd")
    if picker_script:
        wiesel=picker_script.new()
        wiesel.setup(api,adapter)
    var squads=api.load_script("components/infantry/sandbox_squads.gd")
    if squads:
        infantry=squads.new()
        infantry.setup(api)
    var library=api.load_script("fleet_cards.gd")
    if library:
        fleet=library.new()
        fleet.setup(api)

func _assets():
    if cloth:return
    var folder=api.mod_dir.path_join("components")
    var armor=folder.path_join("marder")
    var inf=folder.path_join("infantry")
    var uniforms=api.load_script(inf.path_join("cards.gd"))
    if not uniforms:return
    cloth=uniforms.new()
    cloth.setup(inf)
    marder_display=api.load_script("components/marder/display.gd")
    icon=api.load_texture(armor.path_join("Marder-Icon.png"))

func _button(text: String, description: String) -> Button:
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
        box.bg_color=Color.TRANSPARENT
        b.add_theme_stylebox_override(style,box)
    return b

# NLD hides the stock tabs and draws a new row over them. Keep the original
# tab as the stable key, but parent the button to the row that takes clicks.
func _tab_row(t):
    var row=picker.get_node_or_null("NldRow%d" % t.side)
    if row is Control and not row.is_queued_for_deletion() and row.visible and row.get("side")==t.side:
        var ui=row.get("ui")
        if row.has_method("_spans") and row.has_method("_at") and is_instance_valid(ui) and ui.has_method("pick"):
            return row
    return t

func _attach(t,row):
    var side=t.side
    var bw=_button("BUNDESWEHR","German forces with G36 rifles, Marder, Fuchs and Patria vehicles, and air support.")
    bw.name="Bundeswehr"
    row.add_child(bw)
    bw.pressed.connect(_choose.bind(side))
    var line=ColorRect.new()
    line.mouse_filter=Control.MOUSE_FILTER_IGNORE
    line.color=ACCENT
    bw.add_child(line)
    if row==t:adapter.swap(t,AutoBattlerPage._FactionTabs,ArmyTabs)
    row.gui_input.connect(_native_input.bind(row))
    tabs[t]={"bw":bw,"line":line,"on":null,"row":row}

func _detach(t):
    var entry=tabs[t]
    var row=entry.row
    if is_instance_valid(row) and row.gui_input.is_connected(_native_input.bind(row)):
        row.gui_input.disconnect(_native_input.bind(row))
    if is_instance_valid(t) and t is ArmyTabs:
        adapter.swap(t,AutoBattlerPage._FactionTabs,AutoBattlerPage._FactionTabs)
        t.queue_redraw()
    if is_instance_valid(entry.bw):
        entry.bw.hide()
        entry.bw.queue_free()
    tabs.erase(t)

func _layout(t):
    var row=_tab_row(t)
    if tabs.has(t) and (not is_instance_valid(tabs[t].row) or tabs[t].row!=row):_detach(t)
    if not tabs.has(t):_attach(t,row)
    var entry=tabs[t]
    var spans=row._spans()
    if spans.size()<3:return
    var left=roundf(spans[-1].x+spans[-1].y+26)
    var width=minf(142.0,row.size.x-left)
    entry.bw.text="BW" if row!=t and width<120 else "BUNDESWEHR"
    entry.bw.position=Vector2(left,0)
    entry.bw.size=Vector2(maxf(width,1),row.size.y)
    entry.line.position=Vector2(7,row.size.y-5)
    entry.line.size=Vector2(maxf(width-14,0),2)
    var selected=chosen.has(t.side)
    if entry.on!=selected:
        entry.on=selected
        if t is ArmyTabs:
            t.bundeswehr=selected
            t.queue_redraw()
        entry.line.visible=selected
        entry.bw.add_theme_color_override("font_color",ACCENT if selected else DIM)

func _native_input(e,t):
    if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and t._at(e.position)>=0:
        _west(t.side)

func _choose(side):
    if not is_instance_valid(picker) or not picker.is_visible_in_tree():return
    if network and not network.sandbox_host(lobby_edit):return
    var t=picker._tabs[side]
    var row=_tab_row(t)
    if row!=t and row.ui.get("picked") is Array and row.ui.picked.size()>side and row.ui.picked[side]:
        # Ask the other picker to restore its saved army and native cards
        # even when its internal faction number is already BLUE.
        row.ui.pick(side,BLUE)
    if picker.battle.factions[side]!=BLUE:
        picker.set_faction(side,BLUE)
    if picker.battle.factions[side]==BLUE and not chosen.has(side):
        chosen.append(side)
    _picker_view()
    if side in chosen and side not in initialized:
        initialized.append(side)
        _defaults(side)

# Apply the same limits and reservations as real clicks. A restored army
# already includes the extra groups and carriers in its native totals.
func _defaults(side):
    if not wiesel or not infantry or not wiesel.pairs.has(side) or not infantry.pages.has(side):return
    var pair=wiesel.pairs[side]
    var page=infantry.pages[side]
    if pair.restored or page.restored:return
    for tile in page.tiles.values():page.step_card(tile,3)
    for tile in pair.tiles.values():pair.step_card(tile,3)
    for tile in picker._cards[side]:
        if tile.card.tool==CommandLayer.Tool.GRAD and battle.count(side,tile.card)==0:
            picker.step_card(tile,3)
            break

func _west(side):
    chosen.erase(side)
    if wiesel:wiesel.remove_side(side)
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
        initialized.clear()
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
    if not cloth:return
    for c in row:
        if not is_instance_valid(c) or not c.get("card") is Dictionary or not is_instance_valid(c.get("_pic")):continue
        var tool=c.card.get("tool")
        var vehicle=fleet and fleet.CARDS.has(tool)
        var troop=not c.card.get("vehicle",true)
        if tool!=IFV and not troop and not vehicle:continue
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
                if marder_display:tip=marder_display.TOOLTIP
            elif troop and infantry:
                var note=infantry.note(c.card)
                if tool==RIFLE:title="G36"
                elif tool==CommandLayer.Tool.ROCKET and note:title=note.to_upper()
                if note:tip=note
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
    for t in tabs.keys():_detach(t)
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
    var keep={}
    var panel
    if is_instance_valid(tray) and tray.get("_side")==sb.side and tray.get("_faction")==BLUE and tray.get("_cards") is Array:
        var own=sides.has(sb.side)
        _tray_rocket(tray,own)
        if own:
            _cards(tray._cards,keep)
            panel=tray
    if infantry:infantry.deploy(panel,cloth,edited)
    if wiesel:wiesel.deploy(panel)
    _jet(sb.get("_jet_card"),sides.has(sb.side))
    _restore_cards(keep)

var jet_chip
var jet_visible := false
func _jet(chip,own):
    if is_instance_valid(jet_chip) and (chip!=jet_chip or not own):
        jet_chip.visible=jet_visible
        jet_chip=null
    if not own or not is_instance_valid(chip):return
    if chip!=jet_chip or chip.visible:
        jet_chip=chip
        jet_visible=chip.visible
        chip.hide()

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

func end_match():
    if infantry:infantry.clear_tray()
    if wiesel:wiesel.clear_tray()
    _jet(null,false)
    pending.clear()
    sides.clear()
    _restore_cards({})

func close():
    _leave_picker()
    end_match()

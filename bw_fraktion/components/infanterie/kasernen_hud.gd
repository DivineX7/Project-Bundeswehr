extends RefCounted

# Per-match adapter. The game sizes the bay from its stock cards and
# builds the world marker sheet from a separate, fixed list of figures.
var groups
var hud
var scroll
var old_minimum: Vector2
var old_mode: int

func tick(cmd):
    var bar=cmd.get("_rts_sidebar") if is_instance_valid(cmd) else null
    _layout(bar)
    var marks=cmd.get("_unit_marks") if is_instance_valid(cmd) else null
    if marks!=hud:_bind(marks)

func _layout(bar):
    var grid=bar.get("_grid") if is_instance_valid(bar) and bar._category==RtsSidebar.CAT_INFANTRY else null
    var next=grid.get_parent() if is_instance_valid(grid) else null
    if next!=scroll:
        _reset_layout()
        if next is ScrollContainer:
            scroll=next
            old_minimum=scroll.custom_minimum_size
            old_mode=scroll.vertical_scroll_mode
    if not is_instance_valid(scroll):return
    # Leave the radar, tab strip and footer at their native sizes. If the
    # window cannot hold the full grid, show an actual scroll bar.
    var column=bar._column
    var bay=bar._bay
    var other=column.get_combined_minimum_size().y-bay.get_combined_minimum_size().y
    var padding=bay.get_theme_stylebox("panel").get_minimum_size().y
    var room=maxf(0.0,column.size.y-other-padding)
    var wanted=grid.get_combined_minimum_size().y
    var height=maxf(old_minimum.y,minf(room,wanted))
    if scroll.custom_minimum_size.y!=height:scroll.custom_minimum_size.y=height
    var mode=ScrollContainer.SCROLL_MODE_AUTO if room<wanted else old_mode
    if scroll.vertical_scroll_mode!=mode:scroll.vertical_scroll_mode=mode

func _reset_layout():
    if is_instance_valid(scroll):
        scroll.custom_minimum_size=old_minimum
        scroll.vertical_scroll_mode=old_mode
    scroll=null

func _bind(marks):
    if is_instance_valid(hud):
        if hud.child_entered_tree.is_connected(_view):hud.child_entered_tree.disconnect(_view)
        hud._baked_for=0.0
    hud=marks
    if not is_instance_valid(hud):return
    hud.child_entered_tree.connect(_view)
    if is_instance_valid(hud._vp):_view(hud._vp)
    hud._baked_for=0.0

func _view(view):
    if not view is SubViewport:return
    if not view.child_entered_tree.is_connected(_paint):
        view.child_entered_tree.connect(_paint,CONNECT_ONE_SHOT)
    for child in view.get_children():_paint(child)

# Register before the viewport draws. Use the same packing routine, key
# format and device-pixel scale as the game's other infantry symbols.
func _paint(painter):
    if not is_instance_valid(hud) or not painter.has_method("lay"):return
    if not painter.get("figs") is Dictionary or not painter.get("cells") is Dictionary:return
    var script=hud.get_script()
    var stock=script.fig_key(Faction.Kind.BLUE,&"rifles",-1)
    if not painter.cells.has(stock):return
    var height=roundi(painter.cells[stock].size.y)
    var view=painter.get_parent()
    for group in groups.values():
        var key=script.fig_key(Faction.Kind.BLUE,group.FIG,-1)
        if not group.mark or painter.cells.has(key):continue
        var image=group.mark.get_image()
        image.clear_mipmaps()
        var width=maxi(1,roundi(height*float(image.get_width())/image.get_height()))
        image.resize(width,height,Image.INTERPOLATE_LANCZOS)
        painter.lay(key,Vector2(width,height))
        painter.figs[key]=ImageTexture.create_from_image(image)
        var bottom=ceili(painter.cells[key].end.y)+2
        if bottom>view.size.y:view.size=Vector2i(view.size.x,bottom)
    painter.queue_redraw()

func close():
    _bind(null)
    _reset_layout()
    groups=null

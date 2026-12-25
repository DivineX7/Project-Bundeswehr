extends RefCounted

# Per-match presentation. Never write to UnitFigures, shared faction tables
# or the sidebar texture cache. A second BLUE player can be ordinary WEST.
const T = CommandLayer.Tool
const V = Vehicle.Kind
const DETAILS := {
    T.AMMO_TRUCK:"Ammunition resupply",
    T.LEOPARD:"Main battle tank · 4 passengers on top",
    T.SAM:"Mobile air defense",
    T.EXCAVATOR:"Trench digging and construction",
    T.APC:"14 passengers (10 inside, 4 on top)",
    T.STRYKER:"Machine gun · 16 passengers (10 inside, 6 on top)",
    T.MAXXPRO:"Heavy machine gun · 7 passengers",
    T.TRUCK:"Supply truck",
    T.ARTILLERY:"155 mm · 60 shells · 6 s reload · 350 range",
    T.HIND:"Hellfire missiles and unguided rockets",
    T.BLACKHAWK:"2x MG3 · 12 passengers",
    T.GRAD:"227 mm rocket artillery · 2 × 6 rockets · 45 s full salvo · Automatic resupply"
}
# Title, bundle directory, picture, hull. Support actions keep their own function.
const CARDS := {
    T.AMMO_TRUCK:["Ammo Truck","fuchs","FuchsAmmo.png",V.AMMO],
    T.LEOPARD:["Leopard 2A7V","marder_test","Leopard-Icon.png",V.LEOPARD],
    T.SAM:["Gepard","","",V.SAM],
    T.EXCAVATOR:["Digger","","",V.EXCAVATOR],
    T.APC:["TPz Fuchs","fuchs","Fuchs.png",V.APC],
    T.STRYKER:["Patria 6x6","patria","Patria.png",V.STRYKER],
    T.MAXXPRO:["Dingo 2","dingo","Dingo.png",V.MAXXPRO],
    T.TRUCK:["Zetros","zetros","Zetros.png",V.TRUCK],
    T.ARTILLERY:["PzH 2000","pzh2000_test","PzH2000-Icon.png",V.ARTILLERY],
    T.HIND:["Tiger UHT","tiger","Tiger.png",V.APACHE],
    T.BLACKHAWK:["NH90 TTH","nh90","NH90.png",V.BLACKHAWK],
    T.GRAD:["MARS","mars","MARS.png",V.GRAD],
    T.AIRSTRIKE:["Air Strike","tornado","Tornado-Icon.png",-1],
    T.MINE_DROP:["Mine Drop","tornado","Tornado-Icon.png",-1],
    T.NAPALM:["Napalm","tornado","Tornado-Icon.png",-1]
}

var painter
var api
var by_kind := {}
var textures := {}
var originals := {}
var detail
var previous
var current

func setup(a):
    api=a
    for tool in CARDS:
        var kind=CARDS[tool][3]
        if kind>=0:by_kind[kind]=tool

func icon(t):
    if t in [T.SAM,T.EXCAVATOR]:
        if not painter:
            var script=api.load_script("components/marder_test/display.gd")
            if not script:return null
            painter=script.new()
        return painter.native_icon(t)
    var row=CARDS[t]
    var file=row[1]+"/"+row[2]
    if not textures.has(file):
        var path=api.mod_dir.path_join("components").path_join(file)
        textures[file]=api.load_texture(path)
    return textures[file]

func title(t):
    return CARDS[t][0].to_upper()

func description(t):
    if not DETAILS.has(t):return "Tornado IDS · "+CARDS[t][0]
    var name="MARS II" if t==T.GRAD else CARDS[t][0]
    return name+" · "+DETAILS[t]

func _redraw(c):
    if c.get("_face") is CanvasItem:c._face.queue_redraw()
    c.queue_redraw()

func shop(bar):
    var visible_cards=bar._cards if is_instance_valid(bar) else {}
    for c in originals.keys():
        var old=originals[c]
        if is_instance_valid(c):
            if visible_cards.get(old.tool)==c and c.tool==old.tool:continue
            if c.tool==old.tool:
                if c.label==title(old.tool):c.label=old.label
                if c.texture==old.art:c.texture=old.tex
                if c.get("_image") is TextureRect and c._image.texture==old.art:c._image.texture=old.pic
                if c.tooltip_text==old.tip:c.tooltip_text=old.tooltip
                _redraw(c)
        originals.erase(c)
    for t in visible_cards:
        var c=visible_cards[t]
        if not CARDS.has(t) or not is_instance_valid(c) or c.tool!=t:continue
        var pic=c.get("_image")
        var tex=icon(t)
        if not tex:continue
        if not originals.has(c):
            originals[c]={"tool":t,"label":c.label,"tex":c.texture,"pic":pic.texture if pic is TextureRect else null,
                "tooltip":c.tooltip_text,"art":tex,"tip":""}
        var tip=description(t)
        if c.get("why"):tip+="\n"+c.why
        if c.label==title(t) and c.texture==tex and (not pic is TextureRect or pic.texture==tex) and c.tooltip_text==tip:continue
        originals[c].tip=tip
        c.label=title(t)
        c.tooltip_text=tip
        c.texture=tex
        if pic is TextureRect:pic.texture=tex
        _redraw(c)

func selection(cmd,models,artillery=null):
    var d=cmd.get("_dossier") if is_instance_valid(cmd) else null
    var c=d.get("_hull_card") if is_instance_valid(d) else null
    var unit=null
    if is_instance_valid(c) and d.get("_hulls") is Array and d._hulls.size()==1:
        var v=d._hulls[0]
        if is_instance_valid(v) and models.has(v.get_instance_id()):unit=v
    if is_instance_valid(detail) and (detail!=c or current!=unit or not is_instance_valid(unit)):
        if detail.get("vm") is Dictionary and detail.vm.has("_bw_fleet"):
            detail.show_hull(previous)
        detail=null
        current=null
    if not is_instance_valid(unit) or not c.get("vm") is Dictionary or c.vm.is_empty():return
    var mars = unit.kind==V.GRAD and is_instance_valid(unit.launcher)
    var vm=c.vm
    var fresh=not vm.has("_bw_fleet")
    if fresh:
        previous=vm
        current=unit
        detail=c
    elif mars:
        if vm.get("_bw_rounds")==unit.launcher.rounds and vm.get("name")=="MARS" and vm.get("notes")==DETAILS[T.GRAD]:return
    elif unit.kind!=V.ARTILLERY:return

    var arms=vm.get("arms",[])
    if unit.kind==V.ARTILLERY:
        var rig=artillery.rigs.get(unit.get_instance_id()) if artillery else null
        if rig and (not unit.net_puppet or rig.has("remote")) and not arms.is_empty() and arms[0].has("left"):
            # The stock crew holds its ready timer at 0.5 s during automatic loading.
            var left=artillery.reload_left(rig)
            var full=unit.launcher.round_gap()
            var count=unit.launcher.rounds
            if not fresh and arms[0].left==left and arms[0].get("full")==full and vm.get("_bw_rounds")==count:return
            arms=arms.duplicate()
            arms[0]=arms[0].duplicate()
            arms[0].left=left
            arms[0].full=full
            if arms.size()>1 and unit.launcher.has_method("configure_shell"):
                arms[1]=arms[1].duplicate()
                arms[1].word="%d mm" % unit.launcher.CALIBRE_MM
                arms[1].n=count
                arms[1].max=unit.launcher.full_rounds()
        elif not fresh:return
    vm=vm.duplicate()
    if unit.kind==V.ARTILLERY and vm.has("arms"):
        vm.arms=arms
        vm._bw_rounds=unit.launcher.rounds
        vm.rounds=unit.launcher.rounds
    var t=by_kind[unit.kind]
    vm._bw_fleet=true
    vm.name=CARDS[t][0]
    vm.notes=DETAILS[t]
    if unit.kind==V.APACHE:
        # Retain native ammunition counts and reload state on the two launchers.
        vm.arms=arms.filter(func(row):
            var word=str(row.get("word","")).to_upper()
            return "HELLFIRE" in word or "MISSILE" in word or "ROCKET" in word)
    if mars:
        var count=clampi(unit.launcher.rounds,0,12)
        vm._bw_rounds=count
        vm.rounds=count
        vm.arms=[{"word":"227 mm  %d/12" % count,"arm":2,"n":count,"max":12,"look":0,"fill":0.0}]
    var photo=icon(t)
    if photo:vm.photo=photo
    c.show_hull(vm)

func clear():
    shop(null)
    selection(null,{})
    originals.clear()
    textures.clear()

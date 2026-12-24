extends SceneTree

# Native AutoBattle tool IDs, independent of the mod's matching logic.
const TROOPS = {9:"Rifleman",10:"Gunner",12:"Marksman",11:"Medic",27:"RPG",13:"Drone Op",
    21:"Mortar Team",31:"Engineer",56:"ATGM Team",59:"Recon Squad"}
const VEHICLES = {34:"Leopard 2A7V",14:"TPZ FUCHS",36:"MARDER 1A3",64:"PATRIA",
    18:"PzH 2000",23:"TIGER UHT",52:"NH90 TTH",48:"GEPARD",63:"DINGO 2",75:"DIGGER"}
const ART = {"fuchs":"Fuchs.png","patria":"Patria.png","dingo":"Dingo.png",
    "nh90":"NH90.png","tiger":"Tiger.png","zetros":"Zetros.png","mars":"MARS.png",
    "pzh2000_test":"PzH2000-Icon.png","tornado":"Tornado-Icon.png"}
const MENU = {14:"fuchs",64:"patria",63:"dingo",52:"nh90",18:"pzh2000_test",23:"tiger"}
const EXTRA_ART = ["dingo/DingoMark.png","fuchs/FuchsMark.png","fuchs/FuchsAmmo.png",
    "marder_test/Marder-Icon.png","marder_test/Leopard-Icon.png","marder_test/Marder-Mark.png",
    "bw_fraktion/components/wiesel/MK20-Mark.png","bw_fraktion/components/wiesel/TOW-Mark.png",
    "patria/Patria-Side.png","pzh2000_test/PzH2000-Mark.png","tiger/Tiger-Mark.png","zetros/ZetrosMark.png"]

func check_art(folder,known):
    for file in DirAccess.get_files_at(base.path_join(folder)):
        if file.get_extension().to_lower()=="png":
            var path = folder.path_join(file)
            check(path in known,"Unregistered image "+path)
    for child in DirAccess.get_directories_at(base.path_join(folder)):
        check_art(folder.path_join(child),known)

class Picture extends Control:
    var tex
    var region = Rect2(.1,.2,.6,.7)
class Tile extends Control:
    var card
    var tex
    var _pic = Picture.new()
    var _image = TextureRect.new()
    var texture
    var tool
    var label
    func _init(id,stock):
        tool = id
        label = "FLAKPANZER" if id==48 else ("DIGGER" if id==75 else "STOCK")
        card = {"tool":id,"vehicle":id in VEHICLES,"name":label,"hull":6 if id==34 else -1}
        add_child(_pic)
        add_child(_image)
        tex = stock
        _pic.tex = stock
        texture = stock
        _image.texture = stock
class Provider extends Node:
    var art
    func card_icon(source): return art.icon(source)
    var painted = {}
    func _is_gepard(v): return v.kind==99
    func artillery_tool(): return 18
    func log_info(_msg): pass
    var rigs = {}
    var _rigs = {}
    var _leopards = {}
    var replacements = {}
    var _display
    var icon
    var portrait
    var ammo_portrait
    var photo
    var api
    var west_map
    const SHOP_NAME = "PzH 2000"
    var TITLE = "Tiger UHT"
    const TOOLTIP = "Tiger"
    func tool(): return 52
class TestPanel extends Control:
    var _hulls = []
    var _roster = self
    var rows = []
    var _hull_card = self
    var _photo = Picture.new()
    var kind = 7
    var dead = false
    func _init():
        add_child(_photo)

class Shop extends Control:
    var _grid = self
    var _texture_cache = {}

var base = ProjectSettings.globalize_path("res://../").simplify_path()
var stock = ImageTexture.new()
var providers = {}
var failures = []
var display
var portraits
var bundle = Node.new()

func check(ok,where):
    if not ok:
        failures.append(where)
        print("FAIL ",where)

func instance(path):
    var script = GDScript.new()
    script.source_code = FileAccess.get_file_as_string(base.path_join(path))
    if script.reload()!=OK:
        push_error(path)
        quit(1)
    return script.new()

func asset(path):
    var image = Image.load_from_file(base.path_join(path))
    check(image!=null and image.get_used_rect().has_area(),path)
    return ImageTexture.create_from_image(image)

func _initialize():
    call_deferred("run")

func run():
    root.add_child(bundle)
    display = instance("marder_test/display.gd")
    display.setup(base.path_join("marder_test"),36)
    display.bundle = bundle
    for id in [48,75]:
        var image = Image.create(32,32,false,Image.FORMAT_RGBA8)
        image.fill_rect(Rect2i(1,1,30,30),Color.WHITE)
        var icon = display._camouflage(ImageTexture.create_from_image(image))
        var out = icon.get_image()
        check(out.get_used_rect()==image.get_used_rect() and out.get_pixel(10,10)!=Color.WHITE,"Camouflage "+str(id))
        display.native_icons[id] = icon
    portraits = instance("portraits/main.gd")
    bundle.add_child(portraits)
    var modules = ART.keys()+["marder_test","infanterie","digger"]
    var known = EXTRA_ART.duplicate()
    # Registry cards use their own IDs even when they share a native tool.
    var units = instance("units/main.gd")
    units.api = {"mod_dir":base.path_join("units")}
    units.registry = instance("units/registry.gd")
    var spec = {"id":"bw_wiesel_mk20","title":"Wiesel 1 MK20","kind":9,"tool":36,
        "price_factor":0.4,"crew":2,"fit":func(_v): return true,
        "icon":"wiesel/MK20.png"}
    known.append("units/"+spec.icon)
    check(units.register_vehicle(spec),"Register Wiesel card")
    var icon = units.icons.get(spec.id)
    check(icon and icon.get_image().get_used_rect().has_area() and icon != display.icon,"Wiesel card texture")
    spec = spec.duplicate()
    spec.id = "bw_wiesel_tow"
    spec.title = "Wiesel 1 TOW"
    spec.icon = "wiesel/TOW.png"
    known.append("units/"+spec.icon)
    check(units.register_vehicle(spec),"Register Wiesel TOW card")
    var tow_icon = units.icons.get(spec.id)
    check(tow_icon and tow_icon != icon and tow_icon.get_image().get_used_rect().has_area(),"TOW card texture")
    units.free()
    for key in ART: known.append(key+"/"+ART[key])
    for file in EXTRA_ART: asset(file)
    var entry = instance("main.gd")
    for key in entry.PARTS:
        check(key in modules or key in ["portraits","units"],"No icon case for module "+key)
        check_art(key,known)
    entry.free()
    for key in modules:
        var p = Provider.new()
        p.name = "Mod_bundeswehr_"+key
        if key in ["tiger","fuchs","nh90","patria","dingo","zetros","pzh2000_test"]:
            var source = instance(key+"/main.gd")
            p.TITLE = source.TITLE
            source.free()
        bundle.add_child(p)
        providers[key] = p
        if key in ART:
            p.icon = asset(key+"/"+ART[key])
            p.photo = p.icon
            p.portrait = p.icon
    providers.fuchs.ammo_portrait = asset("fuchs/FuchsAmmo.png")
    providers.marder_test._display = display
    var inf = providers.infanterie
    inf.art = instance("infanterie/karten.gd")
    inf.art.setup(base.path_join("infanterie"))
    inf.api = {"mod_dir":base.path_join("infanterie")}
    inf.west_map = providers.fuchs.icon
    inf.set_process(true)
    menu()
    sidebar()
    artillery()
    dossier()
    group_names()
    bundle.free()
    print("ICON_TEST_DONE failures=",failures.size())
    quit(1 if failures else 0)

func menu():
    var row = []
    var originals = {}
    var pixels = {}
    var materials = {}
    var fixtures = OS.get_environment("BW_CARD_FIXTURES")
    var preview = Image.create(1050,360,false,Image.FORMAT_RGBA8)
    preview.fill(Color("111111"))
    for id in TROOPS.keys()+VEHICLES.keys():
        var tile = Tile.new(id,stock)
        if id in TROOPS:
            var sample = Image.create(32,32,false,Image.FORMAT_RGBA8)
            sample.fill_rect(Rect2i(1,1,30,30),Color("c4a873"))
            sample.set_pixel(7,7,Color("346abc"))
            if fixtures:
                sample = Image.load_from_file(fixtures.path_join(TROOPS[id].to_upper()+".png"))
            originals[id] = ImageTexture.create_from_image(sample)
            pixels[id] = sample.get_data()
            tile.tex = originals[id]
            tile._pic.tex = originals[id]
            materials[id] = ShaderMaterial.new()
            tile._pic.material = materials[id]
        bundle.add_child(tile)
        row.append(tile)
    var current = {}
    display._patch_row(row,current,true)
    for tile in row:
        if tile.tool in TROOPS:
            tile._pic.tex = originals[tile.tool]
            tile.tex = originals[tile.tool]
        if tile.tool in [48,75]:
            tile._pic.tex = stock
            tile.card.name = "FLAKPANZER" if tile.tool==48 else "DIGGER"
    display._patch_row(row,current,true)
    for id in [14,64,63,52]:
        var key = MENU[id]
        var mod = instance(key+"/main.gd")
        mod.icon = providers[key].icon
        if id==52: mod.game = providers.nh90
        else: mod.tool_id = id
        mod._patch(row,{})
        for tile in row:
            if tile.tool==id:
                check(tile._pic.tex==mod.icon and tile.tex==mod.icon and tile.card.name==VEHICLES[id],"Sandbox "+key)
        mod.free()
    for tile in row:
        var id = tile.tool
        if id in [14,64,63,52]: continue
        if id in VEHICLES: check(tile.card.name==VEHICLES[id],"Sandbox label "+VEHICLES[id])
        if id in TROOPS:
            check(tile._pic.material==materials[id] and tile.tex==tile._pic.tex and tile.tex!=originals[id],
                "Sandbox texture "+TROOPS[id])
            var img = tile.tex.get_image().duplicate()
            var before = originals[id].get_image()
            check(before.get_data()==pixels[id],"Original modified "+TROOPS[id])
            check(img.get_used_rect()==before.get_used_rect(),"Sandbox crop "+TROOPS[id])
            if fixtures:
                var sand = 0
                var changed = 0
                var alpha_ok = true
                for y in range(0,img.get_height(),4):
                    for x in range(0,img.get_width(),4):
                        var c = before.get_pixel(x,y)
                        var p = img.get_pixel(x,y)
                        if c.a!=p.a: alpha_ok = false
                        if c.a>.8 and c.r-c.b>.09 and c.r-c.g<.10:
                            sand += 1
                            if p.r<c.r*.9 and p.g>p.b: changed += 1
                print(TROOPS[id]," ",changed,"/",sand)
                check(alpha_ok,"Alpha "+TROOPS[id])
                check(sand>20 and changed>.6*sand,"Visible camouflage "+TROOPS[id])
                var i = row.find(tile)
                img.clear_mipmaps()
                img.resize(208,172,Image.INTERPOLATE_LANCZOS)
                preview.blend_rect(img,Rect2i(0,0,208,172),Vector2i(i%5*210,int(i/5)*180))
            else:
                var c = img.get_pixel(10,10)
                check(c.r<.7 and c.g>c.b and img.get_pixel(7,7).b<.5,"Sand and tape "+TROOPS[id])
        else:
            var expected = display.leo_icon if id==34 else display.icon
            if id in MENU: expected = providers[MENU[id]].icon
            if id in [48,75]: expected = display.native_icons[id]
            check(expected and tile.tex==expected and tile._pic.tex==expected,"Sandbox "+VEHICLES[id])
    if fixtures and OS.get_environment("BW_CARD_PREVIEW"):
        check(preview.save_png(OS.get_environment("BW_CARD_PREVIEW"))==OK,"Save preview")
    display._sync_panels({},[],display._paint_picker)
    for tile in row:
        if tile.tool in TROOPS:
            check(tile.tex==originals[tile.tool] and tile._pic.tex==tile.tex,"Restore "+TROOPS[tile.tool])
    display._patch_row(row,{},false)
    for tile in row:
        if tile.tool in TROOPS:
            check(tile._pic.tex==providers.infanterie.card_icon(originals[tile.tool]),"Deploy "+TROOPS[tile.tool])
    display._sync_panels({},[],display._paint_picker)
    for tile in row:
        if tile.tool in TROOPS: continue
        check(not tile._pic.material,"Sandbox leaked camouflage "+str(tile.tool))
        if tile.tool in [48,75]:
            check(tile._pic.tex==stock and tile.tex==stock and tile.card.name!= "GEPARD","Sandbox restore "+str(tile.tool))

func sidebar():
    var grid = Control.new()
    bundle.add_child(grid)
    for id in [34,36,48,75]:
        var tile = Tile.new(id,stock)
        grid.add_child(tile)
        if id in [34,36]:
            display._card(tile)
            var expected = display.icon if id==36 else display.leo_icon
            check(tile.texture==expected and tile._image.texture==expected and tile.label==VEHICLES[id],"RTS "+VEHICLES[id])
            display._card(tile,true)
            check(tile._image.texture==stock,"RTS restore "+VEHICLES[id])
        else:
            var mat = ShaderMaterial.new()
            mat.shader = Shader.new()
            mat.shader.code = "shader_type canvas_item; uniform float pick; void fragment(){vec4 c = COLOR; COLOR = c;}"
            tile._image.material = mat
    display._rts_art(grid,{})
    for tile in grid.get_children():
        if tile.tool in [48,75]:
            check(tile._image.material.shader.code.contains("bw_tint") and tile.label==VEHICLES[tile.tool],"RTS "+str(tile.tool))
    display._release_art({})
    for tile in grid.get_children():
        if tile.tool in [48,75]:
            check(not tile._image.material.shader.code.contains("bw_tint"),"RTS restore "+str(tile.tool))

func artillery():
    var shop = Shop.new()
    bundle.add_child(shop)
    var rocket = Tile.new(101,stock)
    shop.add_child(rocket)
    shop._texture_cache[101] = stock
    # Only the shop methods are independent of Defilade's physics classes.
    var code = FileAccess.get_file_as_string(base.path_join("mars/main.gd"))
    var script = GDScript.new()
    script.source_code = "extends Node\nvar icon\nvar labels = {}\nvar icon_cache\nvar cached_grad\n" + code.substr(
        code.find("func _redraw("),code.find("func _clear_dossier(")-code.find("func _redraw(")
    ).replace("CommandLayer.Tool.GRAD","101")
    if script.reload()!=OK:
        check(false,"MARS shop script")
        return
    var mars = script.new()
    mars.icon = providers.mars.icon
    var gun = Tile.new(18,stock)
    gun.card = null
    gun.label = "M119 HOWITZER"
    shop.add_child(gun)
    var pzh = instance("pzh2000_test/main.gd")
    pzh.api = providers.pzh2000_test
    pzh.figures = pzh.api
    pzh.photo = pzh.api.photo
    pzh._scan_cards([gun],{})
    for refresh in 2:
        rocket._image.texture = stock
        gun._image.texture = stock
        gun.label = "M119 HOWITZER"
        mars._shop(shop)
        pzh._sync_icons()
        check(rocket.label=="MARS" and rocket._image.texture==mars.icon and rocket.texture==mars.icon and
            shop._texture_cache[101]==mars.icon,"RTS MARS")
        check(gun.label=="PzH 2000" and gun._image.texture==pzh.photo and gun.texture==pzh.photo,"RTS PzH")
    mars._shop(null)
    check(rocket._image.texture==stock and shop._texture_cache[101]==stock,"MARS restore")
    mars.free()
    pzh.free()

func group_refresh(panel,rows):
    panel.rows = rows
    portraits._sync(panel)

func group_names():
    var panel = TestPanel.new()
    bundle.add_child(panel)
    var rows = []
    for i in 4:
        var tiger = TestPanel.new()
        panel.add_child(tiger)
        panel._hulls.append(tiger)
        providers.tiger.rigs[tiger.get_instance_id()] = {}
        rows.append({"hull":true,"body":tiger,"glyph":6,"name":"AH-64","hp":.95-i*.11,"word":"","tone":1})
    var stock_rows = rows.duplicate(true)
    for refresh in 2:
        rows = stock_rows.duplicate(true)
        group_refresh(panel,rows)
        for i in 4:
            var expected = stock_rows[i].duplicate()
            expected.name = "Tiger UHT"
            check(rows[i]==expected,"Tiger group row "+str(i))
    var other = panel._hulls[1]
    providers.tiger.rigs.erase(other.get_instance_id())
    var nh = panel._hulls[2]
    providers.tiger.rigs.erase(nh.get_instance_id())
    providers.nh90.rigs[nh.get_instance_id()] = {}
    rows = stock_rows.duplicate(true)
    rows[2].name = "UH-60"
    rows.reverse()
    group_refresh(panel,rows)
    check(rows.map(func(r):return r.name)==["Tiger UHT","NH90 TTH","AH-64","Tiger UHT"],"Mixed group by body")
    panel._hulls[0].set_meta("bw_unit_id","bw_wiesel_mk20")
    rows[3].name = "Wiesel 1 MK20"
    group_refresh(panel,rows)
    check(rows[3].name=="Wiesel 1 MK20","Wiesel retains its own name")
    panel._hulls[0].set_meta("bw_unit_id","bw_wiesel_tow")
    rows[3].name = "Wiesel 1 TOW"
    group_refresh(panel,rows)
    check(rows[3].name=="Wiesel 1 TOW","Wiesel TOW retains its own name")
    panel._hulls = [panel._hulls[3]]
    portraits._sync(panel)
    check(rows[0].name=="AH-64" and rows[1].name=="UH-60" and rows[3].name=="Wiesel 1 TOW",
        "Single selection releases only our group names")
    panel._hulls.clear()
    portraits._sync(panel)
    panel.free()

func dossier():
    var titles = {"tiger":"Tiger UHT","nh90":"NH90 TTH","patria":"Patria","marder_test":"Marder 1A3",
        "leopard":"Leopard 2A7V","gepard":"Gepard","digger":"Digger","fuchs":"TPz Fuchs",
        "mars":"MARS","pzh2000_test":"Panzerhaubitze 2000","dingo":"Dingo 2","zetros":"Zetros",
        "ammo":"","tornado":""}
    for key in ART.keys()+["marder_test","leopard","ammo","gepard","digger"]:
        var panel = TestPanel.new()
        bundle.add_child(panel)
        var id = panel.get_instance_id()
        panel._hulls = [panel]
        var p = providers.fuchs if key=="ammo" else providers.get(key,providers.marder_test)
        var expected = p.icon
        match key:
            "gepard":
                panel.kind = 99
                p._leopards[id] = {}
                expected = display.native_icons[48]
            "digger":
                p.painted[id] = []
                expected = display.native_icons[75]
            "marder_test":
                p._rigs[id] = {}
                expected = display.icon
            "leopard":
                p._leopards[id] = {}
                expected = display.leo_icon
            "tornado": p.replacements[id] = {}
            "ammo":
                p.rigs[id] = {"ammo":true}
                expected = p.ammo_portrait
            _: p.rigs[id] = {}
        check(portraits._group_title(panel)==titles[key],"Group name "+key)
        var pic = panel._photo
        var region = pic.region
        for refresh in 2:
            pic.tex = stock
            portraits._sync(panel)
            check(expected and pic.tex!=stock and pic.tex==portraits.portraits.get(expected) and
                pic.tex.get_size()==Vector2(480,312) and pic.region==Rect2(0,0,1,1),"HUD "+key)
        panel._hulls.clear()
        portraits._sync(panel)
        check(pic.tex==stock and pic.region==region,"HUD restore "+key)
        panel.free()

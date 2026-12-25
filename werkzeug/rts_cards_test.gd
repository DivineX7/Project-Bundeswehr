extends SceneTree
class Sidebar extends Node:
    var _rts_sidebar = self
    var _texture_cache = {}
class Tile extends Control:
    var texture
    var _image = TextureRect.new()
    var _face = Control.new()
    var tool = 23
    var label = "TEST"
class Bridge:
    func tool(): return 23
func _initialize():
    call_deferred("run")
func check_descriptions():
    var bar=preload("res://fleet_cards_fixture.gd").new()
    var fleet=bar.create()
    var t=fleet.T
    var seats={t.LEOPARD:4,t.APC:14,t.STRYKER:16,t.MAXXPRO:7,t.BLACKHAWK:12}
    for tool in fleet.CARDS:
        var tip=fleet.description(tool)
        if seats.has(tool):
            assert(("%d passengers" % seats[tool]) in tip)
        else:
            assert("passengers" not in tip)
    var tile=Tile.new()
    tile.tool=t.BLACKHAWK
    tile.tooltip_text="Original"
    tile.add_child(tile._image)
    tile.add_child(tile._face)
    bar._cards[tile.tool]=tile
    fleet.shop(bar)
    assert(tile.tooltip_text==fleet.description(tile.tool))
    assert(tile.tooltip_text=="NH90 TTH · 2x MG3 · 12 passengers")
    fleet.clear()
    assert(tile.tooltip_text=="Original")
    tile.free()

func run():
    check_descriptions()
    var count = 0
    for name in ["fuchs","dingo","patria","nh90","tiger","zetros"]:
        var path = ProjectSettings.globalize_path("res://../"+name+"/main.gd").simplify_path()
        var script = GDScript.new()
        script.source_code = FileAccess.get_file_as_string(path)
        if script.reload()!=OK:
            push_error(path)
            quit(1)
            return
        var mod = script.new()
        var tile = Tile.new()
        root.add_child(tile)
        tile.add_child(tile._image)
        tile.add_child(tile._face)
        mod.icon = ImageTexture.new()
        var stock = ImageTexture.new()
        if name == "tiger":
            mod.labels[tile] = ["old","",23,stock,stock]
        else:
            if name == "nh90": mod.game = Bridge.new()
            else: mod.tool_id = 23
            mod.cards[tile] = [false,"old",stock,stock,"",23]
        var bar = Sidebar.new()
        bar._texture_cache[23] = stock
        mod._bind_rts_cache(bar)
        for i in 120:
            tile.label = "STOCK"
            if i%4==0:
                tile.texture = mod.icon
                tile._image.texture = mod.icon
            elif i%3!=0: tile.texture = stock
            if i%4!=0 and i%3!=1: tile._image.texture = stock
            mod._sync_rts_icons()
            if bar._texture_cache[23] != mod.icon:
                quit(5)
                return
            if tile.label != mod.TITLE.to_upper() or tile.texture != mod.icon or tile._image.texture != mod.icon:
                push_error(path)
                quit(2)
                return
        tile.tool = 34
        tile._image.texture = stock
        mod._sync_rts_icons()
        if tile._image.texture != stock:
            quit(3)
            return
        mod._bind_rts_cache(null)
        if bar._texture_cache[23] != stock:
            quit(6)
            return
        bar.free()
        tile.free()
        mod._sync_rts_icons()
        mod.free()
        count += 1
    print("PASS ",count," scripts")
    quit()

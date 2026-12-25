extends SceneTree
class Tile extends Control:
    var texture
    var _image = TextureRect.new()
    var _face = Control.new()
    var tool = 23
    var label = "TEST"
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
        var bar = preload("res://fleet_cards_fixture.gd").new()
        var fleet = bar.create()
        var ids = {"fuchs":fleet.T.APC,"dingo":fleet.T.MAXXPRO,"patria":fleet.T.STRYKER,
            "nh90":fleet.T.BLACKHAWK,"tiger":fleet.T.HIND,"zetros":fleet.T.TRUCK}
        var tile = Tile.new()
        root.add_child(tile)
        tile.add_child(tile._image)
        tile.add_child(tile._face)
        tile.tool = ids[name]
        var stock = ImageTexture.new()
        tile.texture = stock
        tile._image.texture = stock
        bar._cards[tile.tool] = tile
        var icon = fleet.icon(tile.tool)
        assert(icon and icon.get_width()>0)
        for i in 120:
            tile.label = "STOCK"
            if i%3: tile.texture = stock
            if i%4: tile._image.texture = stock
            fleet.shop(bar)
            assert(tile.texture == icon and tile._image.texture == icon)
            assert(tile.label==fleet.title(tile.tool))
        bar._cards.clear()
        fleet.shop(bar)
        assert(tile.label=="STOCK" and tile.texture==stock and tile._image.texture==stock)
        fleet.clear()
        tile.free()
        count += 1
    assert(count==6)
    print("FLEET_CARDS_OK")
    quit()

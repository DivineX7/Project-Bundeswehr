extends SceneTree

class Tile extends Control:
    var tool: int
    var label: String
    var texture = GradientTexture1D.new()
    var _image = TextureRect.new()
    func _init(id, title):
        tool = id
        label = title
        add_child(_image)
        _image.texture = texture
func _initialize():
    var shop = Node.new()
    var gun = Tile.new(1, "A-10 STRIKE")
    var napalm = Tile.new(2, "NAPALM")
    var other = Tile.new(3, "JDAM")
    var air = Tile.new(4, "AIR STRIKE")
    var mines = Tile.new(5, "MINE DROP")
    var air_stock = air.texture
    mines.texture = air_stock
    mines._image.texture = air_stock
    var stock = gun.texture
    for tile in [gun,napalm,other,air,mines]: shop.add_child(tile)
    # Exercise the actual faction shop, including removal and stock restoration.
    var bar = preload("res://fleet_cards_fixture.gd").new()
    var faction = bar.create()
    var tools = faction.T
    gun.tool = tools.SU35
    for tile in [gun,napalm,other,air,mines]:
        bar._cards[tile.tool] = tile
    faction.shop(bar)
    assert(faction.originals.size()==3 and not faction.originals.has(gun))
    var tornado = faction.icon(tools.AIRSTRIKE)
    assert(tornado and tornado.get_width()==600)
    for tile in [napalm,air,mines]:
        assert(tile.texture==tornado and tile._image.texture==tornado)
    assert(gun.label=="A-10 STRIKE" and gun.texture==stock and other.label=="JDAM")
    air._image.texture = air_stock
    faction.shop(bar)
    assert(air._image.texture==tornado)
    faction.clear()
    assert(air.texture==air_stock and mines._image.texture==air_stock and napalm.texture!=tornado)
    shop.free()
    print("TORNADO SHOP OK")
    quit()

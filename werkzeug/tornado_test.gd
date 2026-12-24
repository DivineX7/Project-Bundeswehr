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

class Shop extends Node:
    var command = self
    var _rts_sidebar = self
    var _grid = self
    var team = 0
    func west(t): return t == 0
    func get_game(): return self

func _initialize():
    var mod = load("res://../tornado/main.gd").new()
    var shop = Shop.new()
    mod.api = shop
    mod.game = shop
    var img = Image.load_from_file(ProjectSettings.globalize_path("res://../tornado/Tornado-Icon.png").simplify_path())
    assert(img and img.get_width() == 600)
    mod.icon = ImageTexture.create_from_image(img)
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
    mod._process(0.2)
    assert(gun.label == "GUN STRIKE" and napalm.label == "NAPALM")
    assert(other.label == "JDAM" and other.texture != mod.icon)
    assert(air.label == "AIR STRIKE" and air.tool == 4)
    assert(mines.label == "MINE DROP" and mines.tool == 5)
    for tile in [gun,napalm,air,mines]:
        assert(tile.texture == mod.icon and tile._image.texture == mod.icon)
    gun.label = "A-10 STRIKE"
    gun._image.texture = stock
    air._image.texture = air_stock
    mines._image.texture = air_stock
    mod._process(0.01)
    assert(mines._image.texture == mod.icon and mines.label == "MINE DROP")
    assert(air._image.texture == mod.icon and air.label == "AIR STRIKE")
    assert(gun.label == "GUN STRIKE" and gun._image.texture == mod.icon)
    shop.team = 1
    mod._process(0.2)
    assert(gun.label == "A-10 STRIKE" and gun.texture == stock and gun._image.texture == stock)
    assert(napalm.texture != mod.icon)
    assert(air.texture == air_stock and air._image.texture == air_stock)
    assert(mines.texture == air_stock and mines._image.texture == air_stock)
    shop.team = 0
    mod._process(0.2)
    assert(gun.label == "GUN STRIKE")
    mod._scan([])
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
    gun.tool = 1
    mod._process(0.2)
    gun.free()
    mod._scan([])
    assert(mod.cards.is_empty() and napalm.texture != mod.icon)
    shop.free()
    mod.free()
    print("TORNADO SHOP OK")
    quit()

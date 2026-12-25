extends RefCounted

# Match the mock hull and shop IDs in pzh2000_test.gd. Keep the two stock
# air actions distinct from the three actions that use the Tornado.
const TYPES = """
class Vehicle:
    enum Kind { OTHER, ARTILLERY, AMMO, LEOPARD, SAM, EXCAVATOR, APC, STRYKER, MAXXPRO, TRUCK, APACHE, BLACKHAWK, GRAD }
class CommandLayer:
    enum Tool { SU35, ARTILLERY, NAPALM, JDAM, AIRSTRIKE, MINE_DROP, AMMO_TRUCK, LEOPARD, SAM, EXCAVATOR, APC, STRYKER, MAXXPRO, TRUCK, HIND, BLACKHAWK, GRAD }
"""

var mod_dir = ProjectSettings.globalize_path("res://../project_bundeswehr").simplify_path()
var _cards := {}

func load_texture(path):
    var image = Image.load_from_file(path)
    assert(image and not image.is_empty())
    return ImageTexture.create_from_image(image)

func create():
    var script = GDScript.new()
    script.source_code = FileAccess.get_file_as_string(mod_dir.path_join("fleet_cards.gd")) + "\n" + TYPES
    if script.reload()!=OK: return null
    var cards = script.new()
    cards.setup(self)
    return cards

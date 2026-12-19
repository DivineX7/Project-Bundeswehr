extends SceneTree

class Flight extends Node3D:
    var _rotor = Node3D.new()
    var _tail = Node3D.new()
    var airframe_name = "UH-60"
    var mast_y = 4.0
    var door_gun
    var guns = []

class Hull extends Node3D:
    var heli = Flight.new()
    var dead = false
    var team = 0
    var kind = 1

class Bridge:
    var cache = {"0|blackhawk|16":"original", "1|blackhawk|16":"east", "0|recon|16":"drone"}
    func badge_key(): return "0|blackhawk|16"
    func figures(): return cache
    func tool(): return 42
    func west(): return 0
    func matches(v): return v.kind == 1 and v.team == 0

class TestPanel extends Control:
    var _unit_marks = self
    var _baked_for = 1.0
    var command = self
    var sandbox = self
    var _tray = self
    var _rts_sidebar = self
    var _grid = Node.new()
    var _cards = []
    var _faction = 0
    var _dossier = self
    var _hulls = []
    var _hull_card = self
    var vm = {"name":"UH-60"}
    func show_hull(data): vm = data

class Tile extends Control:
    var tool = 42
    var label = "UH-60"
    var texture
    var _image = TextureRect.new()
    var card
    var tex
    var _pic = self
    func _init(): add_child(_image)

var panel = TestPanel.new()
var mod_dir = ProjectSettings.globalize_path("res://../nh90")
func get_game(): return panel

var online = false
var vehicles = []
func is_in_match(): return true
func is_online_mp(): return online
func get_vehicles(): return vehicles
func load_script(path):
    if path == "game.gd": return Bridge
    return load("res://../nh90/"+path)
func log_warn(message): push_error(message)
func load_gltf(path):
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    assert(doc.append_from_file(ProjectSettings.globalize_path("res://../nh90/"+path),state)==OK)
    return doc.generate_scene(state)

func _initialize():
    call_deferred("run")

func run():
    root.add_child(panel)
    panel.add_child(panel._grid)
    var buy = Tile.new()
    panel._grid.add_child(buy)
    var drone = Tile.new()
    drone.tool = -107
    drone.label = "RECON"
    panel._grid.add_child(drone)
    var tray = Tile.new()
    panel.add_child(tray)
    var original = {"tool":42, "name":"UH-60"}
    tray.card = original
    panel._cards = [tray]
    var mod = load("res://../nh90/main.gd").new()
    root.add_child(mod)
    mod._mod_init(self)
    for i in 5:
        var hull = Hull.new()
        vehicles.append(hull)
        root.add_child(hull)
        hull.add_child(hull.heli)
        hull.heli.add_child(hull.heli._rotor)
        hull.heli.add_child(hull.heli._tail)
    vehicles[1].team = 1
    vehicles[2].set_meta("ctd_recon",true)
    vehicles[3].set_meta("ctd_airframe","uh1")
    vehicles[4].kind = 2
    var v = vehicles[0]
    panel._hulls = [v]
    var f = v.heli
    var skin = MeshInstance3D.new()
    skin.layers = 5
    f.add_child(skin)
    f.door_gun = f
    v.rotation.y = .45
    for side in [-1,1]:
        var mount = Node3D.new()
        f.add_child(mount)
        mount.position = Vector3(side*2,1,-2)
        mount.rotation.y = -side*PI/2
        var cradle = Node3D.new()
        mount.add_child(cradle)
        var barrel = MeshInstance3D.new()
        barrel.layers = 9
        cradle.add_child(barrel)
        var muzzle = Marker3D.new()
        cradle.add_child(muzzle)
        muzzle.position = Vector3.FORWARD
        var flash = MeshInstance3D.new()
        flash.name = "Flash"
        muzzle.add_child(flash)
        f.guns.append({"root":mount, "rest":mount.transform, "cradle":cradle,
            "muzzle":muzzle, "old":mount.transform, "barrel":barrel})
    f._rotor.rotation.y = .8
    f._tail.rotation.x = -.3
    mod._process(.2)
    mod._process(.2)
    assert(mod.rigs.size() == 1 and skin.layers == 0)
    assert(panel._baked_for == 0 and mod.game.cache["0|blackhawk|16"] == mod.badge)
    assert(mod.game.cache["1|blackhawk|16"] == "east" and mod.game.cache["0|recon|16"] == "drone")
    var mask = mod.badge.get_image()
    assert(mask.get_pixel(0,0).a == 0 and mask.get_pixel(96,32) == Color.WHITE)
    panel._baked_for = 1.5
    assert(mod.icon and mod.icon.get_image().get_pixel(0,0).a == 0)
    assert(buy.label == "NH90 TTH" and buy.texture == mod.icon and buy._image.texture == mod.icon)
    assert(tray.card.name == "NH90 TTH" and tray.tex == mod.icon and original.name == "UH-60")
    assert(panel.vm.name == "NH90 TTH" and panel.vm.photo == mod.photo)
    var bounds = mod.icon.get_image().get_used_rect()
    assert(bounds.position.x >= 50 and bounds.end.x <= 574)
    assert(bounds.position.y >= 108 and bounds.end.y <= 300)
    assert(mod.photo.get_size() == Vector2(176,106))
    var portrait = mod.photo.get_image().get_used_rect()
    assert(portrait.size.x <= 160 and portrait.position.x >= 8 and portrait.end.x <= 168)
    assert(absf(float(portrait.size.x)/portrait.size.y - float(bounds.size.x)/bounds.size.y) < .1)
    # Native updates, including a reused dictionary, must never flash stock art.
    for i in 12:
        if i % 2 == 0: panel.vm = {}
        panel.vm.name = "UH-60"
        panel.vm.photo = null
        panel.vm.riders = i
        mod._process(.008)
        assert(panel.vm.name == "NH90 TTH" and panel.vm.photo == mod.photo and panel.vm.riders == i)
    panel._hulls = [vehicles[1]]
    panel.vm = {"name":"Other"}
    mod._process(.008)
    assert(panel.vm.name == "Other")
    panel._hulls = [v]
    panel.vm = {"name":"UH-60"}
    mod._process(.008)
    assert(panel.vm.name == "NH90 TTH" and panel.vm.photo == mod.photo)
    assert(drone.label == "RECON" and drone.texture == null)
    panel._faction = 1
    mod._process(.2)
    assert(tray.card == original and tray.tex == null)
    assert(panel._baked_for == 1.5)
    panel._faction = 0
    var r = mod.rigs[v.get_instance_id()]
    assert(r.mounts.size() == 2)
    for gun in f.guns:
        var side = signf(gun.old.origin.x)
        var pivot = r.art.to_local(gun.root.global_position)
        print("NH90 MG ",pivot)
        assert(absf(pivot.x-side*1.42)<.12 and absf(pivot.y-2)<.1 and absf(pivot.z+.07)<.12)
        assert(gun.rest.origin == gun.root.position and gun.barrel.layers == 0)
        var tip = gun.cradle.get_node("NH90MG")
        assert(gun.root.has_node("NH90Mount") and tip.mesh.get_surface_count() > 5)
        # Check that the merged mesh retains the sight and mount foot.
        assert(tip.get_aabb().end.y > .135)
        assert(gun.root.get_node("NH90Mount").get_aabb().position.y < -.36)
        assert(absf(tip.scale.z-.73)<.001 and absf(tip.get_aabb().position.z+1.0535)<.0001)
        assert(tip.is_visible_in_tree() and tip.layers != 0)
        assert(gun.muzzle.get_node("Flash").layers == 1)
        for angle in [-.6,0,.6]:
            gun.root.rotation.y = -side*PI/2+angle
            gun.cradle.rotation.x = angle*.5
            var end = tip.to_global(Vector3(0,.022,-1.0535))
            assert(end.distance_to(gun.muzzle.global_position)<.0001)
    assert(r.art.find_children("*","MeshInstance3D",true,false).size() == 14)
    assert(r.main.global_position.distance_to(Vector3(0,4,0)) < .001)
    assert(r.tail.position.z > 10 and r.tail.position.x < -.6)
    assert(is_equal_approx(r.main.rotation.y,.8) and is_equal_approx(r.tail.rotation.x,-.3))
    assert(f.airframe_name == "NH90 TTH")
    online = true
    mod._process(.01)
    assert(mod.rigs.is_empty() and skin.layers == 5 and f.airframe_name == "UH-60")
    assert(buy.label == "UH-60" and buy.texture == null and panel.vm.name == "UH-60")
    assert(mod.game.cache["0|blackhawk|16"] == "original" and panel._baked_for == 0)
    for gun in f.guns:
        assert(gun.barrel.layers == 9 and gun.rest == gun.old and gun.root.transform == gun.old)
        assert(gun.muzzle.position == Vector3.FORWARD and not gun.cradle.has_node("NH90MG") and not gun.root.has_node("NH90Mount"))
    online = false
    mod._process(.2)
    assert(mod.rigs.size() == 1)
    v.dead = true
    mod._process(.01)
    assert(mod.rigs.is_empty() and skin.layers == 5)
    v.dead = false
    mod._process(.2)
    mod._mod_unload()
    assert(mod.game.cache["0|blackhawk|16"] == "original")
    assert(tray.card == original and buy.label == "UH-60" and buy._image.texture == null)
    for gun in f.guns:
        assert(gun.barrel.layers == 9 and gun.rest == gun.old and gun.root.transform == gun.old)
        assert(gun.muzzle.position == Vector3.FORWARD and not gun.cradle.has_node("NH90MG") and not gun.root.has_node("NH90Mount"))
    assert(not f.has_node("BundeswehrNH90") and skin.layers == 5 and f.airframe_name == "UH-60")
    print("NH90_OK")
    quit()

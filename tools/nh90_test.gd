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
    func matches(v): return v.kind == 1 and v.team == 0
var mod_dir = ProjectSettings.globalize_path("res://../project_bundeswehr/components/nh90")
var vehicles = []
func load_script(path):
    if path == "game.gd": return Bridge
    return load("res://../project_bundeswehr/components/nh90/"+path)
func log_warn(message): push_error(message)
func load_gltf(path):
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    assert(doc.append_from_file(ProjectSettings.globalize_path("res://../project_bundeswehr/components/nh90/"+path),state)==OK)
    return doc.generate_scene(state)

func _initialize():
    call_deferred("run")

func run():
    var mod = load("res://../project_bundeswehr/components/nh90/main.gd").new()
    root.add_child(mod)
    mod._mod_init(self)
    for i in 2:
        var hull = Hull.new()
        vehicles.append(hull)
        root.add_child(hull)
        hull.add_child(hull.heli)
        hull.heli.add_child(hull.heli._rotor)
        hull.heli.add_child(hull.heli._tail)
    vehicles[1].team = 1
    var v = vehicles[0]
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
    assert(mod._eligible(v) and not mod._eligible(vehicles[1]))
    mod._attach(v)
    var r = mod.rigs[v.get_instance_id()]
    assert(mod.rigs.size() == 1 and skin.layers == 0)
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
    assert(f.airframe_name == "NH90 TTH")
    mod._remove(v.get_instance_id())
    assert(mod.rigs.is_empty() and skin.layers == 5 and f.airframe_name == "UH-60")
    for gun in f.guns:
        assert(gun.barrel.layers == 9 and gun.rest == gun.old and gun.root.transform == gun.old)
        assert(gun.muzzle.position == Vector3.FORWARD and not gun.cradle.has_node("NH90MG") and not gun.root.has_node("NH90Mount"))
    v.dead = true
    assert(not mod._eligible(v))
    # This fixture creates the door-gun templates without Fleet.dispose().
    for piece in mod.mg3.values():
        if is_instance_valid(piece):piece.free()
    mod.template.free()
    mod.free()
    assert(not f.has_node("BundeswehrNH90") and skin.layers == 5 and f.airframe_name == "UH-60")
    print("NH90_OK")
    quit()

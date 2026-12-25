extends SceneTree

# The faction supplies both models. Defilade still owns movement and targeting.
class Hull extends Node3D:
    var dead = false
    var _mg = Node3D.new()
    var _mg_barrel = Node3D.new()
    var _mg_muzzle = Marker3D.new()
    var _mg_barrel_rest_z = 0.0

func matches(v):
    return not v.dead

func _initialize():
    run.call_deferred()

func run():
    quit(1)
    for name in ["Dingo","Zetros"]:
        var folder = OS.get_cmdline_user_args()[0].path_join(name.to_lower())
        var part = load(folder.path_join("main.gd")).new()
        var doc = GLTFDocument.new()
        var state = GLTFState.new()
        assert(doc.append_from_file(folder.path_join(name+".glb"),state)==OK)
        part.template = doc.generate_scene(state)
        if name=="Zetros": part.bridge = self
        var v = Hull.new()
        root.add_child(v)
        var model = Node3D.new()
        model.name = "Model"
        v.add_child(model)
        var body = MeshInstance3D.new()
        body.name = "Hull"
        body.mesh = BoxMesh.new()
        body.layers = 5
        model.add_child(body)
        v.add_child(v._mg)
        v._mg.add_child(v._mg_barrel)
        v._mg_barrel.add_child(v._mg_muzzle)
        v._mg_muzzle.position = Vector3.FORWARD
        var id = v.get_instance_id()
        part._attach(v)
        var rig = part.rigs[id]
        assert(body.layers==0 and rig.art.is_inside_tree())
        v.position.z -= 1
        v.rotation.y = 0.08
        v._mg.rotation.y = 0.12
        v._mg_barrel.rotation.x = 0.24
        part._animate(rig,0.2)
        assert(rig.steer>0 and rig.roll<0)
        if name=="Dingo":
            assert(rig.front.size()==2 and is_equal_approx(rig.rear.rotation.z,rig.roll))
            assert(is_equal_approx(rig.turret.rotation.y,0.12) and is_equal_approx(rig.gun.rotation.z,0.24))
            assert(v._mg_muzzle.global_position.is_equal_approx(rig.tip.global_position))
        else:
            assert(rig.wheels.size()==4)
            for i in 4:
                assert(is_equal_approx(rig.wheels[i].rotation.y,rig.steer if i<2 else 0.0))
        part._remove(id)
        assert(part.rigs.is_empty() and body.layers==5 and v._mg_muzzle.position==Vector3.FORWARD)
        part.template.free()
        part.free()
        v.free()
    print("TRANSPORT_OK")
    quit(0)

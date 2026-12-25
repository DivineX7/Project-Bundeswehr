extends SceneTree
var mod_dir
func log_info(t): print(t)
func log_warn(t): push_error(t)
func load_gltf(f):
    var doc=GLTFDocument.new()
    var state=GLTFState.new()
    assert(doc.append_from_file(mod_dir.path_join(f),state)==OK)
    return doc.generate_scene(state)
func _initialize():
    run.call_deferred()
func check_faction_models():
    mod_dir = ProjectSettings.globalize_path("res://../project_bundeswehr/components/patria").simplify_path()
    var faction = load(mod_dir.path_join("main.gd")).new()
    faction.api = self
    assert(faction.load_models() and faction.models.size() == 3)
    var paint = faction.models[0].mesh.surface_get_material(0)
    assert(paint and paint.albedo_texture)
    var wheels = load(mod_dir.path_join("wheels.gd"))
    for hull in faction.models:
        for path in [".","Ramp","Turret","Turret/Gun","WheelR1"]:
            assert(hull.get_node(path).mesh.surface_get_material(0) == paint)
        var batch = wheels.batch(hull)
        assert(batch.multimesh.instance_count == 6 and batch.multimesh.mesh.surface_get_material(0) == paint)
        hull.free()
    faction.free()

func run():
    check_faction_models()
    print("PATRIA_MOD_OK")
    quit()

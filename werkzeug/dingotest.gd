extends RefCounted
var mod_dir
func is_online_mp(): return false
func log_warn(s): print(s)
func load_script(file):
    var script = GDScript.new()
    script.source_code = FileAccess.get_file_as_string(mod_dir.path_join(file))
    if script.reload()!=OK: return null
    return script
func load_gltf(file):
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    if doc.append_from_file(mod_dir.path_join(file),state)!=OK: return null
    return doc.generate_scene(state)
class Tile extends Control:
    var tool = CommandLayer.Tool.MAXXPRO
    var label = "MRAP"
    var texture
    var _image = TextureRect.new()
func run(node):
    mod_dir = OS.get_executable_path().get_base_dir().path_join("mods/bundeswehr/dingo")
    var f = FileAccess.open(node.path+"/test.txt",FileAccess.WRITE)
    f.store_line("start")
    f.flush()
    var mod = load_script("main.gd").new()
    node.add_child(mod)
    mod._mod_init(self)
    f.store_line(str("loaded ",mod.is_processing()," tool ",mod.tool_id))
    f.flush()
    mod.set_process(false)
    var v = Vehicle.new()
    v.kind = Vehicle.Kind.MAXXPRO
    v._build_visual()
    v.process_mode = Node.PROCESS_MODE_DISABLED
    node.add_child(v)
    var original = v._mg_muzzle.position
    var kit = v._mg_cls
    var hull = v.get_node_or_null("Model/Sprung/Hull")
    if not hull: hull = v.get_node("Model/Hull")
    var layers = hull.layers
    mod._attach(v)
    assert(mod.rigs.has(v.get_instance_id()) and hull.layers == 0)
    var r = mod.rigs[v.get_instance_id()]
    for a in [0.0,1.2,-2.5]:
        v._mg.rotation.y = a
        v._mg_barrel.rotation.x = a*.1
        mod._animate(r,.02)
        f.store_line(str("tip ",r.tip.global_position," error ",r.tip.global_position.distance_to(v._mg_muzzle.global_position)," aim ",r.tip.global_basis.x.dot(-v._mg_barrel.global_basis.z)," kit ",kit==v._mg_cls," belt ",v._mg_belt))
    var target = Vehicle.new()
    target.kind = Vehicle.Kind.KOZAK
    target._build_visual()
    target.process_mode = Node.PROCESS_MODE_DISABLED
    node.add_child(target)
    target.position = r.tip.global_position+r.tip.global_basis.x*25
    f.store_line(str("eligible ",mod._eligible(v)," kozak ",mod._eligible(target)))
    f.flush()
    v._mg_fire(target)
    f.store_line(str("fired ",v._mg_rounds," belt ",v._mg_belt," cd ",v._mg_cd))
    target.queue_free()
    var c = Tile.new()
    mod._patch([c],{})
    f.store_line(str(c.label," ",c.texture.get_size()," hidden ",hull.layers))
    mod._mod_unload()
    assert(hull.layers == layers and v._mg_muzzle.position == original)
    f.store_line(str("restored ",v._mg_muzzle.position==original," ",c.label," ",hull.layers))
    f.close()
    c._image.free()
    c.free()
    v.queue_free()
    mod.queue_free()

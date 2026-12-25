extends SceneTree

# Render both faction assets from the in-game model, including its rocket pods.
func _initialize():
    render.call_deferred()

func render():
    var folder = ProjectSettings.globalize_path("res://../project_bundeswehr/components/tiger").simplify_path()
    var vp = SubViewport.new()
    vp.size = Vector2i(2560,1440)
    vp.msaa_3d = Viewport.MSAA_4X
    vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    vp.transparent_bg = true
    root.add_child(vp)
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    if doc.append_from_file(folder.path_join("Tiger.glb"),state) != OK:
        quit(1)
        return
    var art = load(folder.path_join("model.gd")).new().build(doc.generate_scene(state))
    vp.add_child(art)
    var env = Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("e2ecff")
    env.ambient_light_energy = 1.08
    for i in 2:
        var light = DirectionalLight3D.new()
        vp.add_child(light)
        light.rotation_degrees = [Vector3(-53,-135,0),Vector3(-30,60,0)][i]
        light.light_energy = [1.45,1.28][i]
        light.light_specular = .14
        light.light_color = [Color("fff0da"),Color("deeaff")][i]
        light.shadow_enabled = i == 0
        light.directional_shadow_max_distance = 60
        light.shadow_opacity = .66
    var cam = Camera3D.new()
    cam.environment = env
    vp.add_child(cam)
    cam.fov = 14.3
    cam.position = Vector3(27,5.8,-18)
    cam.look_at(Vector3(0,2.88,.4))
    art.get_node("MainRotor").rotation.y = .40
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var img = vp.get_texture().get_image()
    var rect = img.get_used_rect()
    print("Tiger render bounds ",rect)
    if rect.size.x == 0 or not Rect2i(Vector2i.ZERO,img.get_size()).encloses(rect.grow(4)):
        quit(2)
        return
    img.resize(640,360,Image.INTERPOLATE_LANCZOS)
    img.fix_alpha_edges()
    if img.save_png(folder.path_join("Tiger.png")) != OK:
        quit(3)
        return
    cam.projection = Camera3D.PROJECTION_ORTHOGONAL
    cam.size = 10
    cam.position = Vector3(35,2.4,1)
    cam.look_at(Vector3(0,2.4,1))
    art.get_node("MainRotor").rotation.y = .06
    var white = StandardMaterial3D.new()
    white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    for node in art.find_children("*","GeometryInstance3D",true,false):
        node.material_override = white
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    img = vp.get_texture().get_image()
    rect = img.get_used_rect()
    print("Tiger mark bounds ",rect)
    if rect.size.x == 0 or not Rect2i(Vector2i.ZERO,img.get_size()).encloses(rect.grow(4)):
        quit(4)
        return
    img = img.get_region(rect.grow(4))
    img.resize(355,roundi(355.0*img.get_height()/img.get_width()),Image.INTERPOLATE_LANCZOS)
    img.fix_alpha_edges()
    quit(img.save_png(ProjectSettings.globalize_path("res://Tiger-Mark.png")))

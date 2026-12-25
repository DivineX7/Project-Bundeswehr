extends SceneTree
const DIR = "res://../project_bundeswehr/components/pzh2000/"
func _initialize():
    call_deferred("run")
func run():
    var vp=SubViewport.new()
    vp.size=Vector2i(2048,1280)
    vp.msaa_3d=Viewport.MSAA_4X
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    vp.transparent_bg=true
    root.add_child(vp)
    var doc=GLTFDocument.new()
    var state=GLTFState.new()
    var err=doc.append_from_file(ProjectSettings.globalize_path(DIR+"PzH2000.glb").simplify_path(),state)
    assert(err==OK)
    var art=doc.generate_scene(state)
    vp.add_child(art)
    var pivot=Node3D.new()
    vp.add_child(pivot)
    pivot.position=Vector3(0,2.489,-2.25)
    for m in art.find_children("*","MeshInstance3D",true,false):
        var key=str(m.get_parent().name)
        if "cannon" in key: m.reparent(pivot,true)
        if key.begins_with("antenna"): m.visible=false
    pivot.rotation.x=-0.16
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("e5efff")
    env.ambient_light_energy=0.78
    for i in 3:
        var light=DirectionalLight3D.new()
        vp.add_child(light)
        light.rotation_degrees=[Vector3(-43,47,0),Vector3(-20,-120,0),Vector3(-25,125,0)][i]
        light.light_energy=[1.65,0.82,0.45][i]
        light.light_color=[Color("fff0da"),Color("e0edff"),Color("fff4db")][i]
        light.shadow_enabled=i==0
        light.shadow_opacity=.57
    var cam=Camera3D.new()
    cam.environment=env
    vp.add_child(cam)
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=8.5
    cam.position=Vector3(16,6.7,10)
    cam.look_at(Vector3(0,1.6,0))
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var img=vp.get_texture().get_image()
    var rect=img.get_used_rect()
    print(rect)
    assert(rect.position.x>8 and rect.end.x<img.get_width()-8 and rect.position.y>8 and rect.end.y<img.get_height()-8)
    img=img.get_region(rect.grow(16))
    img.fix_alpha_edges()
    img.resize(600,roundi(600.0*img.get_height()/img.get_width()),Image.INTERPOLATE_LANCZOS)
    img.fix_alpha_edges()
    quit(img.save_png(ProjectSettings.globalize_path(DIR+"PzH2000-Icon.png").simplify_path()))

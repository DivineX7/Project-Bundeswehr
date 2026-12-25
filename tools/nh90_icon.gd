extends SceneTree
class Door extends RefCounted:
    var guns = []
func _initialize():
    call_deferred("run")
func run():
    var vp=SubViewport.new()
    vp.size=Vector2i(1920,1080)
    vp.msaa_3d=Viewport.MSAA_4X
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    var doc=GLTFDocument.new()
    var state=GLTFState.new()
    assert(doc.append_from_file(ProjectSettings.globalize_path("res://../project_bundeswehr/components/nh90/NH90.glb"),state)==OK)
    var mod=load("res://../project_bundeswehr/components/nh90/main.gd").new()
    var art=mod._prepare(doc.generate_scene(state))
    vp.add_child(art)
    var door=Door.new()
    for side in [-1,1]:
        var mount=Node3D.new()
        art.add_child(mount)
        mount.position.x=side*2
        mount.rotation.y=-side*PI/2
        var cradle=Node3D.new()
        mount.add_child(cradle)
        cradle.rotation.x=-.19
        var muzzle=Marker3D.new()
        cradle.add_child(muzzle)
        door.guns.append({"root":mount,"cradle":cradle,"muzzle":muzzle,"rest":mount.transform})
    mod.mg3 = load("res://../project_bundeswehr/components/nh90/mg3.gd").new().build()
    print(mod._fit_guns(art,door).size())
    mod.free()
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("c4d2df")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("e2ecff")
    env.ambient_light_energy=.95
    vp.transparent_bg=true
    for i in [0,1]:
        var light=DirectionalLight3D.new()
        vp.add_child(light)
        light.rotation_degrees=[Vector3(-53,-135,0),Vector3(-30,60,0)][i]
        light.light_energy=[1.25,1.28][i]
        light.light_color=[Color("fff0da"),Color("deeaff")][i]
        light.shadow_enabled=i==0
        light.directional_shadow_max_distance=60
        light.shadow_opacity=.66
    var cam=Camera3D.new()
    cam.environment=env
    vp.add_child(cam)
    cam.fov=22
    cam.position=Vector3(32,7,-14)
    cam.look_at(Vector3(0,2.4,1.15))
    art.get_node("MainRotor").rotation.y=.40
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var img=vp.get_texture().get_image()
    var rect=img.get_used_rect()
    print(rect)
    assert(rect.position.x>0 and rect.end.x<img.get_width())
    img=img.get_region(rect.grow(6))
    img.fix_alpha_edges()
    img.resize(512,roundi(512.0*img.get_height()/img.get_width()),Image.INTERPOLATE_LANCZOS)
    img.fix_alpha_edges()
    var result=img.save_png(ProjectSettings.globalize_path("res://../project_bundeswehr/components/nh90/NH90.png"))
    quit(result)

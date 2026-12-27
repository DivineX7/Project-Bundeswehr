extends Node3D

# The four imports have matching node names. Share geometry, shaders and
# paint across vehicles. Each track needs its own moving UV transform.
var S
var source
var fx
var sounds
var hull
var turret
var cannon
var tube
var rack
var ramp
var ports=[]
var mg_marker
var rockets=[]
var tracks=[]
var wheels=[]
var geo={}
var saved_material={}
var burnt_material={}
var level=0
var hp=500
var recoil=0.
var step_phase=0.
var speed=0.
var turn=0.
var start_time=0.
var ramp_open=false
var ramp_pos=0.
var door_hold=0.
var footstep=0.
var passengers=-1
var decals=[]
var fallback
var last_pose:Transform3D
var last_spin=Vector3.ZERO
var saved_layers={}
var muzzle_rest:Transform3D
var sprung
var active=false
var destroyed=false
var wreck_age=0.
var last_hit=Vector3.INF
var near=true

func library(api):
    var scenes=[]
    for f in ["Puma","Puma-LOD1","Puma-LOD2","Puma-Wreck"]:
        var scene=api.load_gltf(f+".glb")
        if not scene:
            for other in scenes:other.free()
            return {}
        scenes.append(scene)
    var art=scenes[0]
    var items={}
    var shader=char_shader()
    var ok=true
    for part in art.find_children("*","MeshInstance3D",true,false):
        var mat=part.mesh.surface_get_material(0)
        mat=mat.duplicate() if mat else StandardMaterial3D.new()
        mat.cull_mode=BaseMaterial3D.CULL_DISABLED
        mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        mat.roughness=1.
        mat.metallic=.23
        var burnt=ShaderMaterial.new()
        burnt.shader=shader
        if mat.albedo_texture:burnt.set_shader_parameter("map",mat.albedo_texture)
        var meshes=[part.mesh]
        for j in range(1,4):
            var other=scenes[j].find_child(part.name,true,false)
            if not other or not other.mesh:
                ok=false
                break
            meshes.append(other.mesh)
        items[part.name]=[meshes,mat,burnt]
    for j in range(1,4):scenes[j].free()
    var body=art.find_child("Body",true,false)
    for path in ["Turret/Mantlet/Barrel/MK30","Turret/Mantlet/MG4","Turret/Launcher/TubeA","Turret/Launcher/TubeB","Ramp"]:
        if not body or not body.has_node(path):ok=false
    if not ok or items.is_empty():
        art.free()
        return {}
    return {"art":art,"items":items}

func build(v,library_data,shape,effects,audio,bank,bus):
    source=v
    S=shape
    name="BundeswehrPuma"
    sprung=get_parent()
    last_pose=v.global_transform
    muzzle_rest=v._mg_muzzle.transform
    var actor=library_data.art.duplicate()
    add_child(actor)
    hull=actor.find_child("Body",true,false)
    for part in actor.find_children("*","MeshInstance3D",true,false):
        var shared=library_data.items[part.name]
        geo[part]=shared[0]
        var mat=shared[1]
        if str(part.name).begins_with("Wheel"):
            wheels.append([part,1. if part.position.x>0 else -1.,part.mesh.get_aabb().size.y*.5])
        if str(part.name).begins_with("Track"):
            mat=mat.duplicate()
            tracks.append([mat,1. if part.name=="TrackR" else -1.,0.10558 if part.name=="TrackR" else 0.11824])
        saved_material[part]=mat
        burnt_material[part]=shared[2]
    turret=hull.get_node("Turret")
    cannon=turret.get_node("Mantlet")
    tube=cannon.get_node("Barrel")
    rack=turret.get_node("Launcher")
    ramp=hull.get_node("Ramp")
    ports=[tube.get_node("MK30"),cannon.get_node("MG4"),rack.get_node("TubeA"),rack.get_node("TubeB")]
    mg_marker=Marker3D.new()
    ports[1].add_child(mg_marker)
    fixtures()
    set_lod(0)
    fx=effects.new()
    fx.S=S
    add_child(fx)
    fx.top_level=true
    fx.global_transform=Transform3D.IDENTITY
    fx.ground_y=global_position.y
    sounds=audio.new()
    add_child(sounds)
    sounds.setup(bank,bus)
    align()
    last_spin=angles()
    passengers=source.bay.aboard() if source.bay else -1
    hp=clampi(ceili(source.hp),1,500)
    set_missiles(source.hull_ammo.tows if source.hull_ammo else 2)

func set_missiles(left):
    rockets[0].visible=left>=2
    rockets[1].visible=left>=1

func restore():
    for part in saved_layers:
        if is_instance_valid(part) and part.layers==0:part.layers=saved_layers[part]
    if is_instance_valid(source) and is_instance_valid(source._mg_muzzle):
        source._mg_muzzle.transform=muzzle_rest
    fx.clear()
    sounds.enable(false)
    hide()
    queue_free()

func angles():
    return Vector3(turret.rotation.y,cannon.rotation.x,rack.rotation.x)

func align():
    if destroyed or not is_instance_valid(source._mg):return
    turret.rotation.y=source._mg.rotation.y
    cannon.rotation.x=source._mg_barrel.rotation.x if is_instance_valid(source._mg_barrel) else source._mg_pitch
    rack.rotation.x=clampf(cannon.rotation.x,deg_to_rad(-5.),deg_to_rad(20.))
    if is_instance_valid(source._mg_muzzle):
        source._mg_muzzle.global_position=ports[0].global_position

func fire(which):
    if destroyed:return
    align()
    if which==0:recoil=.125
    if which>=2:rockets[which-2].hide()
    if not is_visible_in_tree() or not near:return
    var port=ports[which]
    fx.shot(port,-port.global_basis.z,which)
    if which==1:sounds.hit(sounds.MG4,port.global_position,-5.)

func move_door(dt):
    var bay=source.bay
    if not is_instance_valid(bay):return
    var count=bay.aboard()
    var crossing=not bay._exit_queue.is_empty() or not bay._moving.is_empty() or not bay._walk_in.is_empty() or not bay._walk_out.is_empty()
    if crossing or count!=passengers:door_hold=1.2
    passengers=count
    door_hold=maxf(0.,door_hold-dt)
    var opening=bay.door_want>.05 or door_hold>0.
    if opening!=ramp_open:
        ramp_open=opening
        sounds.hit(5 if opening else 6,ramp.global_position,-6.)
    # Ground movement and the server's actual boarding time take precedence
    # over the studio's 1.94 s door travel when soldiers are crossing.
    ramp_pos=move_toward(ramp_pos,1. if opening else 0.,dt/1.94)
    ramp_pos=maxf(ramp_pos,clampf(bay.door,0.,1.))
    ramp.rotation.x=1.63*smoothstep(0.,1.,ramp_pos)
    footstep-=dt
    if crossing and ramp_pos>.55 and footstep<=0.:
        sounds.hit(13,ramp.global_position,-10.5,fx.rng.randf_range(1.11,1.30))
        footstep=.26

func drive(dt):
    var pose=source.global_transform
    var motion=pose.origin-last_pose.origin
    var travel=motion.dot(-(pose.basis.z+last_pose.basis.z).normalized())
    var delta_yaw=last_pose.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    last_pose=pose
    if motion.length()>maxf(2.,dt*40.) or absf(delta_yaw)>1.2:
        travel=0.
        delta_yaw=0.
    speed=travel/dt
    turn=delta_yaw/dt
    var moving=absf(speed)+absf(turn)
    step_phase+=dt*moving
    if hp>0:
        hull.position.y=.003*sin(step_phase*11)*moving
        hull.rotation.z=.002*sin(step_phase*4)*moving
        for tr in tracks:
            var step=(speed+tr[1]*turn*1.28)*dt
            tr[0].uv1_offset.y=fposmod(tr[0].uv1_offset.y-step*tr[2],1.)
        for w in wheels:w[0].rotate_x(-(speed+w[1]*turn*1.28)*dt/w[2])
        if active and moving>.3:fx.dust(self,dt,moving)

func char_shader():
    var sh=Shader.new()
    sh.code="""
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D map:source_color,repeat_enable;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
 vec3 tex=texture(map,UV).rgb;
 float luma=dot(tex,vec3(.3,.55,.15));
 float grain=fract(sin(dot(floor(p*95.),vec3(31.,171.,7.14)))*1349.);
 float v=sin(p.x*7.+sin(p.y*8.))+cos(p.z*5.+sin(p.x*6.))+grain*.6;
 vec3 soot=mix(vec3(.015,.017,.016),vec3(.108,.047,.021),smoothstep(.2,1.5,v));
 ALBEDO=soot*(.48+grain*.59+2.7*luma)+.015*tex;
 ROUGHNESS=.89;
 METALLIC=.28;
 if(!FRONT_FACING)NORMAL=-NORMAL;
}
"""
    return sh

func fixtures():
    var steel=S.paint(Color("373a31"),.6)
    var black=S.paint(Color("101311"),.12)
    var edge=S.paint(Color("585847"),.3)
    var p=ports[1]
    S.beam(p,Vector3(0,0,.39),Vector3(0,0,.063),.032,steel,.023,16)
    S.beam(p,Vector3(0,0,.135),Vector3(0,0,.116),.041,black,.041,16)
    S.beam(p,Vector3(0,0,.082),Vector3.ZERO,.032,steel,.036,16)
    S.beam(p,Vector3(0,0,.001),Vector3(0,0,-.001),.021,black,.021,16)
    for i in [2,3]:
        p=ports[i]
        S.beam(p,Vector3(0,0,.053),Vector3(0,0,.005),.086,steel,.086,16)
        S.beam(p,Vector3(0,0,.005),Vector3(0,0,.002),.074,black,.074,16)
        var cap=S.pivot(p,Vector3.ZERO)
        S.beam(cap,Vector3(0,0,.002),Vector3.ZERO,.064,edge,.064,12)
        S.beam(cap,Vector3(0,0,0),Vector3(0,0,-.002),.047,S.paint(Color("444334")),.042)
        rockets.append(cap)
    # Inner face of the lowered ramp and its anti-slip ribs.
    var inside=S.pivot(ramp,Vector3.ZERO)
    inside.rotation.x=.33
    S.box(inside,Vector3(0,.697,-.039),Vector3(1.307,1.397,.081),steel)
    for j in 13:
        S.box(inside,Vector3(0,.053+.103*j,-.092),Vector3(1.216,.026,.023),edge)
    for side in [-1,1]:
        S.box(inside,Vector3(side*.634,.695,-.097),Vector3(.042,1.39,.082),edge)
        S.box(hull,Vector3(side*.64,1.196,2.25),Vector3(.055,1.29,1.55),black)
        for k in 5:S.box(hull,Vector3(side*.577,1.19,1.6+.26*k),Vector3(.06,1.20,.055),steel)
    S.box(hull,Vector3(0,1.18,1.52),Vector3(1.37,1.35,.055),black)
    S.box(hull,Vector3(0,.56,2.18),Vector3(1.32,.08,1.30),steel)
    S.box(hull,Vector3(0,1.81,2.00),Vector3(.25,.03,.08),S.paint(Color("f79f5d"),0,2.))
    fallback=S.pivot(hull,Vector3.ZERO,"Debris")
    for j in 11:
        var plate=S.box(fallback,Vector3(-1.6+.11*sin(j*2.7),.12,-.96+j*.21),Vector3(.69,.071,.32),steel)
        plate.rotation=Vector3(j*.21,j*.33,j*.07)
        plate.position.x-=.33+abs(sin(j*.7))
    for j in 5:
        S.beam(fallback,Vector3(-1.25,1.56,-.58),Vector3(-1.39+.31*sin(j),1.81+.4*sin(j*2.67),-.5-.52*cos(j)),.04,black,.02)

func set_lod(index):
    level=clampi(index,0,2)
    var n=level if hp>0 else 3
    for part in geo:
        part.mesh=geo[part][n]
        part.material_override=saved_material[part] if hp>0 else burnt_material[part]
    fallback.visible=hp<=0

func mark_hit():
    if decals.size()>=8:decals.pop_front().queue_free()
    var sign_x=-1.
    var z=[0.,-.43,.39,-.24,.23][decals.size()%5]-.66
    if last_hit.is_finite():
        var local=hull.to_local(last_hit)
        sign_x=1. if local.x>0. else -1.
        z=clampf(local.z,-2.36,2.32)
    var pt=hull.to_global(Vector3(sign_x*(1.841+.0008*decals.size()),1.14+fx.rng.randf_range(-.074,.074),z))
    fx.impact(pt,Vector3(sign_x,.27,0),1.0,sounds)
    var mark=QuadMesh.new()
    mark.size=Vector2(.58,.47)
    var sm=ShaderMaterial.new()
    sm.shader=Shader.new()
    sm.shader.code="""
shader_type spatial;
render_mode cull_disabled,depth_draw_never;
void fragment(){
 vec2 p=UV*2.-1.;
 float a=atan(p.x,p.y);
 float grit=fract(sin(dot(floor(p*71.),vec2(11.325,73.41)))*1924.36);
 float d=length(p)*(1.+sin(a*14.5)*.11+sin(a*8.)*.09+grit*.16);
 ALBEDO=mix(vec3(.019,.017,.015),vec3(.11,.072,.052),smoothstep(.15,.43,d))*grit;
 ALPHA=(1.-smoothstep(.27,.96,d))*(1.-grit*.22);
 if(!FRONT_FACING)NORMAL=-NORMAL;
}
"""
    var scorch=S.show_mesh(hull,mark,hull.to_local(pt),sm)
    scorch.rotation.y=sign_x*PI/2.
    scorch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    decals.append(scorch)

func health(next):
    if next<=0 and not destroyed:
        destroyed=true
        # The stock hull hides Model at death. Remain attached to the
        # vehicle so culling, fog and removal keep working on the wreck.
        if get_parent()!=source:reparent(source,true)
        speed=0.
        turn=0.
        recoil=0.
        tube.position.z=0.
        turret.rotation.z=.12
        turret.position.y-=.14
        hull.position.y=-.095
        hull.rotation.z=.056
        hp=0
        set_lod(level)
        if active:fx.explosion(hull.to_global(Vector3(-.32,1.81,0)),sounds,true)
    elif next>0 and destroyed:
        destroyed=false
        if is_instance_valid(sprung):reparent(sprung,false)
        transform=Transform3D.IDENTITY
        hull.transform=Transform3D.IDENTITY
        turret.position.y=1.928543
        turret.rotation.z=0.
        start_time=0.
        wreck_age=0.
        hp=next
        set_lod(level)
        fx.clear()
    elif next<hp and active:
        mark_hit()
    if next>=500:
        for decal in decals:decal.queue_free()
        decals.clear()
    hp=next
    last_hit=Vector3.INF

func tick(dt,audio_enabled):
    if dt<=0.:return
    var cam=get_viewport().get_camera_3d()
    var distance=cam.global_position.distance_to(global_position) if cam else 0.
    near=distance<=175.
    var visible_now=source.is_visible_in_tree() and near
    if active and not visible_now:fx.clear()
    active=visible_now
    sounds.enable(active and audio_enabled)
    fx.ground_y=global_position.y
    var next=0 if source.dead else clampi(ceili(source.hp),1,500)
    if next!=hp:health(next)
    if not destroyed:
        var lod=0 if distance<13. else (1 if distance<23. else 2)
        if lod!=level:set_lod(lod)
        if start_time==0. and not source.net_puppet:
            sounds.hit(0,to_global(Vector3(0,1,-1.7)),-7.)
        start_time+=dt
        drive(dt)
        move_door(dt)
        align()
        if source.hull_ammo:set_missiles(source.hull_ammo.tows)
    else:
        wreck_age+=dt
        cannon.rotation.x=move_toward(cannon.rotation.x,deg_to_rad(-7.),dt*.92)
        rack.rotation.x=move_toward(rack.rotation.x,0.,dt*.82)
    var spin=last_spin.distance_to(angles())>.00001
    last_spin=angles()
    recoil=maxf(0.,recoil-dt)
    tube.position.z=.044*sin(PI*pow(1.-recoil/.125,.64))
    if active:
        var burning=hp<=160 and wreck_age<18.
        if hp<=320 and wreck_age<18.:fx.burn(hull,dt,hp)
        fx.update(dt)
        sounds.update(dt,0. if destroyed else minf(1.,start_time/1.82),speed,turn,spin and not destroyed,float(burning))

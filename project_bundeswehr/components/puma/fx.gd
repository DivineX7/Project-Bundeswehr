extends Node3D
var S
const HOT=Color("fff2be")
const FLARE=Color("ff9420")
const LIGHT=Color("dad7c7")
var sprites=[]
var sparks=[]
var bursts=[]
var missiles=[]
var dust_time=0.
var fire_time=0.
var ground_y=0.
var quad=QuadMesh.new()
var cloud=Shader.new()
var flame=Shader.new()
var rng=RandomNumberGenerator.new()

func _ready():
    rng.seed=4135
    quad.size=Vector2.ONE
    flame.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;
uniform float seed;
uniform float strength;
void vertex(){
    vec3 axis=MODEL_MATRIX[0].xyz;
    vec3 side=cross(normalize(axis),normalize(INV_VIEW_MATRIX[3].xyz-MODEL_MATRIX[3].xyz));
    side=normalize(side+vec3(.00001))*length(MODEL_MATRIX[1].xyz);
    MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(axis,0.),vec4(side,0.),vec4(normalize(cross(axis,side)),0.),MODEL_MATRIX[3]);
}
float h(vec2 p){return fract(sin(dot(p,vec2(54.65,7.23)))*2453.4);}
float n(vec2 p){
 vec2 i=floor(p);vec2 f=fract(p); f=f*f*(3.-2.*f);
 return mix(mix(h(i),h(i+vec2(1.,0.)),f.x),mix(h(i+vec2(0.,1.)),h(i+vec2(1.,1.)),f.x),f.y);
}
void fragment(){
 vec2 uv=UV;
 vec2 p=uv*vec2(10.,6.)+seed;
 float grit=(n(p)+.5*n(p*2.7)+.27*n(p*4.9))*.565;
 float rad=abs(uv.y*2.-1.+(grit-.5)*.49);
 float extent=(1.-uv.x)*.61+.28*sin(uv.x*3.14);
 float core=(1.-smoothstep(.0,extent+.08,rad))*clamp(1.34-uv.x+.52*(grit-.5),0.,1.);
 vec3 col=mix(vec3(1.,.165,.014),vec3(1.,.78,.32),smoothstep(.19,.62,core));
 col=mix(col,vec3(1.,.99,.84),smoothstep(.61,.96,core));
 ALBEDO=col;
 EMISSION=col*strength*(.6+core);
 ALPHA=core*(1.-smoothstep(.72,1.,uv.x));
}
"""
    cloud.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform vec4 tint:source_color;
uniform float angle;
uniform float phase;
uniform float progress;
uniform float heat;
void vertex(){
    mat4 billboard=VIEW_MATRIX*mat4(vec4(INV_VIEW_MATRIX[0].xyz,0.),vec4(INV_VIEW_MATRIX[1].xyz,0.),vec4(INV_VIEW_MATRIX[2].xyz,0.),MODEL_MATRIX[3]);
    MODELVIEW_MATRIX=billboard*mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),vec4(0.,0.,0.,1.));
}
float hash(vec2 p){
    vec3 n=fract(vec3(p.xyx)*.1031);
    n+=dot(n,n.yzx+33.33);
    return fract((n.x+n.y)*n.z);
}
float noise(vec2 p){
    vec2 i=floor(p);
    vec2 f=fract(p); f=f*f*(3.-2.*f);
    return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.,1.)),f.x),f.y);
}
void fragment(){
    vec2 v=(UV-.5)*2.;
    float d=length(v);
    float phi=angle+progress*.6;
    vec2 p=mat2(vec2(cos(phi),sin(phi)),vec2(-sin(phi),cos(phi)))*v*2.+phase;
    float n=.5*noise(p)+.285*noise(p*2.7+progress)+.15*noise(p*6.-progress)+.065*noise(p*14.);
    float soft=clamp(1.0-d*1.38+(n-.45)*.93,0.,1.);
    vec3 fire=mix(vec3(.98,.11,.015),vec3(1.,.72,.15),smoothstep(.15,.55,soft));
    fire=mix(fire,vec3(1.,.97,.78),smoothstep(.58,.8,soft));
    ALBEDO=mix(tint.rgb*(.61+n*.65+(.55-UV.y)*.33),fire,min(1.,heat));
    EMISSION=heat*fire*(.86+1.15*soft);
    ALPHA=tint.a*smoothstep(.0,.68,soft)*(1.-smoothstep(.78,1.,d))*pow(1.-progress,1.3);
}
"""

func restore_body(entry):
    if is_instance_valid(entry[4]) and entry[4].layers==0:entry[4].layers=entry[5]

func clear():
    for entry in missiles:restore_body(entry)
    for a in [sprites,sparks,bursts,missiles]:
        for e in a:
            if is_instance_valid(e[0]):e[0].queue_free()
        a.clear()
    dust_time=0.
    fire_time=0.

func jitter(r):
    return Vector3(rng.randf_range(-r,r),rng.randf_range(-r,r),rng.randf_range(-r,r))

func puff(pt,vel,start,grow,life,tint,alpha,heat=0.):
    if sprites.size()>=256:return
    if sprites.size()>350:return
    var m=ShaderMaterial.new()
    m.shader=cloud
    m.set_shader_parameter("tint",Color(tint,alpha))
    m.set_shader_parameter("angle",rng.randf()*6.28)
    m.set_shader_parameter("phase",rng.randf()*44.)
    m.set_shader_parameter("heat",heat)
    var n=S.show_mesh(self,quad,pt,m)
    n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    n.scale=Vector3.ONE*start
    sprites.append([n,vel,start,grow,life,0.,m,heat])

func lamp(at,reach,power,duration,parent=null):
    var l=OmniLight3D.new()
    (parent if parent else self).add_child(l)
    l.position=at
    l.light_color=Color("ffb151")
    l.light_energy=power
    l.omni_range=reach
    bursts.append([l,duration,0.,power])

func spray(at,dir,count,amount):
    for i in count:
        var vel=(dir+jitter(.94)+Vector3.UP*.43).normalized()*rng.randf_range(.8,8.2)*amount
        var n=S.beam(self,at,at+vel*.012,.008*amount,S.paint(FLARE,0.,3.7),.002)
        n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        sparks.append([n,at,vel,rng.randf_range(.12,.58)*amount,0.])

func flash(port,kind):
    var power=[1.,.41,1.22,1.22][kind]
    var t=[.095,.055,.14,.14][kind]
    var n=S.pivot(port,Vector3.ZERO,"Blitz")
    if kind<2:
        for j in 13:
            var a=j*2.4
            var r=.055 if j<3 else rng.randf_range(.107,.24)
            var length=rng.randf_range(.54,.83) if j<3 else rng.randf_range(.023,.38)
            var v=Vector3(sin(a)*r,cos(a)*r,length*-1.)*power
            var mat=ShaderMaterial.new()
            mat.shader=flame
            mat.set_shader_parameter("strength",1.24 if j<3 else .63)
            mat.set_shader_parameter("seed",rng.randf()*19.)
            var jet=S.show_mesh(n,quad,v*.50,mat)
            var b=Basis(Quaternion(Vector3.RIGHT,v.normalized()))
            jet.basis=b*Basis.from_scale(Vector3(v.length(),(.28 if j<3 else .087)*power,1.))
            jet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    bursts.append([n,t,0.,0.])
    lamp(Vector3(0,0,-.23*power),power*2.6,4.4*power,t*1.39,port)

func shot(port,dir,which):
    var pt=port.global_position
    var heavy=which>=2
    var k=[1.,.38,1.13,1.13][which]
    flash(port,which)
    if heavy:
        for j in 12:
            var back=pt-dir*1.32
            puff(back,-dir*rng.randf_range(.6,3.)+jitter(1.),.24,2.1,1.92,LIGHT,.63)
        lamp(pt-dir*1.4,2.,4.,.23)
    for i in (17 if heavy else (9 if which==0 else 4)):
        var v=(jitter(.99)+dir*rng.randf_range(.15,2.5))*k
        puff(pt+dir*.06*k,v,.09*k,rng.randf_range(.85,1.41)*k,rng.randf_range(.68,1.49),LIGHT,.49)
    for i in (2 if heavy else 5):
        puff(pt+dir*(.06+i*.093)*k,jitter(.4),(.29+i*.063)*k,.16,.13 if which!=1 else .068,FLARE,.81 if heavy else .92,1.3)

# Use the actual guided round as the only source of motion. The renderer
# owns no simulated hits, range cut-off or damage.
func follow(rocket):
    var pt=rocket.global_position
    var node=S.pivot(self,pt,"MELLS")
    node.global_basis=rocket.global_basis
    var skin=S.paint(Color("666846"),.34)
    var top=S.paint(Color("383937"),.49)
    S.beam(node,Vector3(0,0,.24),Vector3(0,0,-.57),.063,skin,.063,16)
    S.beam(node,Vector3(0,0,-.57),Vector3(0,0,-.77),.063,top,.021,16)
    S.beam(node,Vector3(0,0,-.44),Vector3(0,0,-.475),.065,S.paint(Color("caad50")))
    var fins=S.pivot(node,Vector3.ZERO,"Fins")
    fins.scale=Vector3(.23,.23,1.)
    for i in 4:
        var f=S.pivot(fins,Vector3.ZERO)
        f.rotation.z=i*PI/2
        S.box(f,Vector3(0,.084,.14),Vector3(.007,.112,.12),top)
        S.box(f,Vector3(0,.11,-.18),Vector3(.007,.155,.19),skin)
    S.beam(node,Vector3(0,0,.24),Vector3(0,0,.84),.063,S.paint(HOT,0.,3.5),.002).hide()
    var body=rocket.get("_mesh")
    var layers=body.layers if is_instance_valid(body) else 0
    if layers:body.layers=0
    missiles.append([node,rocket,0.,0.,body,layers])

func impact(pt,dir,k,sounds):
    sounds.hit(10,pt,-7.,rng.randf_range(.91,1.07))
    spray(pt,dir,roundi(23*k),k)
    lamp(pt,2.*k,3.8,.12)
    for i in 6:
        puff(pt,(dir+jitter(1.)+Vector3.UP*.48)*k,.17*k,k,.73,Color("968877"),.67,.9 if i<2 else 0.)

func explosion(pt,sounds,kill=false):
    sounds.hit(11,pt,-2.)
    var k=1.68 if kill else 1.
    lamp(pt+Vector3.UP*.87,7.*k,19.*k,.64)
    spray(pt,Vector3.UP,65,1.83*k)
    for i in 35:
        var v=jitter(2.4)
        v.y=absf(v.y)+.65
        puff(pt+jitter(.6),v*k,.45*k,rng.randf_range(1.7,3.9)*k,rng.randf_range(1.15,2.82),Color("383631"),.94,1.85 if i<24 else 0.)
    for i in 20:
        var a=PI*.1*i
        puff(Vector3(pt.x,ground_y+.25,pt.z),Vector3(sin(a),.07,cos(a))*rng.randf_range(3.,7.),.46,2.24,1.58,Color("af9f88"),.71)

func dust(vehicle,dt,moving):
    dust_time-=dt
    if dust_time>0:return
    dust_time=.079
    for side in [-1,1]:
        var at=vehicle.to_global(Vector3(side*1.42,.22,2.21 if vehicle.speed>=0 else -2.37))
        puff(at,Vector3(.19,.32,.04)+jitter(.25),.34,1.84,1.58,Color("b8a784"),minf(.5,.132*moving))

func burn(hull,dt,hp):
    fire_time-=dt
    if fire_time>0:return
    fire_time=.055 if hp<=160 else .131
    var point=hull.to_global(Vector3(-.72,1.84,-1.62))
    var k=1. if hp>0 else 1.63
    if hp<=160:
        for i in (4 if hp==0 else 2):
            var p=point+jitter(.31)
            if i>=2:p=hull.to_global(Vector3(-.87,2.35,.97))+jitter(.31)
            puff(p,Vector3(0,rng.randf_range(1.15,2.3),0)+jitter(.39),.37*k,rng.randf_range(.38,.93)*k,rng.randf_range(.38,.88),Color("512813"),.95,1.81)
        lamp(point+Vector3.UP*.5,2.6,1.6*k,.14)
    var soot=Color("292823") if hp<=160 else Color("797976")
    puff(point+jitter(.16),Vector3(.67,1.42*k,.32)+jitter(.36),.41*k,2.1*k,3.88,soot,.83)

func update(dt):
    for j in range(missiles.size()-1,-1,-1):
        var a=missiles[j]
        var n=a[0]
        if not is_instance_valid(a[1]) or not a[1].is_inside_tree() or not a[1].live:
            restore_body(a)
            n.queue_free()
            missiles.remove_at(j)
            continue
        a[2]+=dt
        var p=a[1].global_position
        var dir=p-n.global_position
        if dir.length_squared()>.00001 and absf(dir.normalized().y)<.999:
            n.look_at(p,Vector3.UP)
        n.global_position=p
        var unfold=.23+.77*smoothstep(.14,.184,a[2])
        n.get_node("Fins").scale=Vector3(unfold,unfold,1.)
        n.get_child(-1).visible=a[2]>.13
        a[3]-=dt
        if a[3]<=0. and a[2]>.13:
            a[3]=.024
            puff(p+n.global_basis.z*.39,jitter(.18)+Vector3.UP*.26,.16,.99,1.63,LIGHT,.77)
            puff(p+n.global_basis.z*.46,jitter(.12),.33,.16,.18,HOT,1.,1.5)
    for j in range(sprites.size()-1,-1,-1):
        var a=sprites[j]
        a[5]+=dt
        if a[5]>=a[4]:
            a[0].queue_free()
            sprites.remove_at(j)
            continue
        var t=a[5]/a[4]
        a[0].position+=a[1]*dt
        a[1]*=exp(-1.34*dt) if a[4]<2. else exp(-.28*dt)
        a[1].y+=dt*.32
        a[0].scale=Vector3.ONE*(a[2]+a[3]*pow(t,.71))
        a[6].set_shader_parameter("progress",t)
        if a[7]>0:a[6].set_shader_parameter("heat",a[7]*(1.-smoothstep(.07,.53,t)))
    for j in range(sparks.size()-1,-1,-1):
        var a=sparks[j]
        a[4]+=dt
        a[2].y-=dt*10.4
        a[1]+=a[2]*dt
        if a[4]>=a[3] or a[1].y<ground_y:
            a[0].queue_free()
            sparks.remove_at(j)
        else:S.along(a[0],a[1],a[1]-a[2]*.018,1.-a[4]/a[3])
    for j in range(bursts.size()-1,-1,-1):
        var a=bursts[j]
        a[2]+=dt
        if a[2]>=a[1]:
            a[0].queue_free()
            bursts.remove_at(j)
        else:
            var f=1.-pow(a[2]/a[1],1.7)
            if a[3]>0:a[0].light_energy=a[3]*f
            else:a[0].scale=Vector3.ONE*f

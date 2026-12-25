extends RefCounted

# Batch the preview parts by material once. Instances share both meshes.
func _merge(group, title):
    var batches := {}
    for part_node in group.get_children():
        var mat = part_node.material_override
        if not batches.has(mat):
            batches[mat] = SurfaceTool.new()
        batches[mat].append_from(part_node.mesh, 0, part_node.transform)
    var mesh := ArrayMesh.new()
    for mat in batches:
        var batch = batches[mat]
        batch.set_material(mat)
        batch.index()
        batch.commit(mesh)
    var result := MeshInstance3D.new()
    result.name = title
    result.mesh = mesh
    result.transform = group.transform
    group.free()
    return result

var metal={}
func finish(code):
    if not metal.has(code):
        var m=ShaderMaterial.new()
        var sh=Shader.new()
        sh.code="""
shader_type spatial;
uniform vec3 paint : source_color;
varying vec3 pos;
varying float bevel;
float hash(vec3 p){
    p=fract(p*vec3(.1031,.103,.0973));
    p+=dot(p,p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}
float noise3(vec3 p){
    vec3 a=floor(p),f=smoothstep(vec3(0.),vec3(1.),fract(p));
    vec3 x=vec3(1,0,0),y=x.zxy,z=x.yzx;
    return mix(mix(mix(hash(a),hash(a+x),f.x),mix(hash(a+y),hash(a+y+x),f.x),f.y),
    mix(mix(hash(a+z),hash(a+x+z),f.x),mix(hash(a+y+z),hash(a+y+x+z),f.x),f.y),f.z);
}
void vertex(){
    pos=VERTEX;
    bevel=clamp((dot(abs(NORMAL),vec3(1.))-1.)*2.,0.,1.);
}
void fragment(){
    float wear=noise3(pos*76.);
    float grit=noise3(pos*330.);
    float stain=noise3(pos*22.);
    ALBEDO=paint*(.55+.32*wear+.17*grit+.31*stain)+vec3(.046,.043,.039)*bevel*smoothstep(.43,.88,wear);
    METALLIC=.12; SPECULAR=.22;
    ROUGHNESS=.68+.11*grit;
}
"""
        m.shader=sh
        m.set_shader_parameter("paint",Color(code))
        metal[code]=m
    return metal[code]
func box(n,x,y,z,w,h,d,c):
    var dim=Vector3(w,h,d)*.5
    var radius=minf(.005,dim[dim.min_axis_index()]*.62)
    var inner=dim-Vector3.ONE*radius
    var st=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for axis in 3:
        var a=(axis+1)%3
        var b=(axis+2)%3
        for signum in [-1,1]:
            for i in 3:
                for j in 3:
                    for k in [0,2,1,1,2,3]:
                        var v=Vector3.ZERO
                        v[axis]=signum*dim[axis]
                        v[a]=[-dim[a],-inner[a],inner[a],dim[a]][i+(k%2)]*signum
                        v[b]=[-dim[b],-inner[b],inner[b],dim[b]][j+(k>>1)]
                        var q=v.clamp(-inner,inner)
                        var norm=(v-q).normalized()
                        st.set_normal(norm)
                        st.add_vertex(q+norm*radius)
    # append_from needs indexed faces on both the boxes and cylinders.
    st.index()
    return part(n,st.commit(),Vector3(x,y,z),c)

func part(n,mesh,p,col):
    var m=MeshInstance3D.new()
    m.mesh=mesh
    m.material_override=finish(col)
    n.add_child(m)
    m.position=p
    return m
func cyl(n,x,y,z,r,h,c,axis=2,top=-1.):
    var b=CylinderMesh.new()
    b.top_radius=r if top<0 else top
    b.bottom_radius=r
    b.height=h
    b.radial_segments=24
    b.rings=0
    var m=part(n,b,Vector3(x,y,z),c)
    if axis==2: m.rotation.x=-PI/2
    if axis==0: m.rotation.z=PI/2
    return m
func build():
    var n=Node3D.new()
    n.scale=Vector3(.66,.68,.73)
    n.position.z=.026
    var black="12171a"
    var gun="292b29"
    var edge="414339"
    var green="41452c"
    var base=Node3D.new()

    base.scale=Vector3(.68,1,.75)
    base.position.z=.02
    box(base,0,-.335,.033,.24,.065,.185,gun)
    cyl(base,0,-.235,-.012,.045,.22,edge,1)
    for y in [-.29,-.15]: cyl(base,0,y,-.012,.062,.047,gun,1)
    box(base,0,-.108,-.012,.196,.035,.114,gun)
    for side in [-1,1]:
        box(base,side*.084,-.056,-.012,.023,.14,.088,edge)
        cyl(base,side*.09,0,-.012,.037,.045,gun,0)
        cyl(base,side*.115,0,-.012,.021,.01,"889399",0)
    box(n,0,.022,-.038,.114,.104,.433,gun)
    box(n,0,.074,-.068,.123,.039,.334,black)
    box(n,0,.097,-.083,.112,.012,.292,edge)
    box(n,0,.045,-.122,.156,.036,.14,edge)
    for z in [.10,.063,-.22]:
        cyl(n,0,.038,z,.012,.127,edge,0)
    box(n,0,-.084,.097,.06,.142,.073,black).rotation.x=-.26
    cyl(n,0,.02,.22,.059,.12,black)
    # Slotted jacket with a recessed inner barrel
    cyl(n,0,.022,-.588,.027,.692,black)
    for side in [-1,1]:
        box(n,0,.022+side*.038,-.552,.071,.014,.61,gun)
        for y in [-.023,.023]:
            box(n,side*.036,.022+y,-.552,.011,.021,.60,gun)
        for i in 10:
            box(n,side*.036,.022,-.28-i*.061,.011,.043,.018,gun)
    for z in [-.261,-.302,-.804,-.858,-.915]:
        cyl(n,0,.022,z,.049,.028,gun if z<-.31 else edge)
    cyl(n,0,.022,-.886,.036,.06,black)
    cyl(n,0,.022,-.947,.046,.054,gun)
    cyl(n,0,.022,-1.005,.028,.09,gun,2,.052)
    cyl(n,0,.022,-1.051,.042,.003,"06090b")
    box(n,0,.085,-.807,.021,.071,.032,gun)
    box(n,0,.123,-.807,.046,.013,.028,edge)
    box(n,0,.119,-.215,.054,.039,.039,gun)
    # Olive ammunition box and curved linked belt
    box(n,-.21,-.105,-.121,.167,.195,.227,green)
    box(n,-.21,-.008,-.121,.18,.023,.24,"373e29")
    box(n,-.21,-.197,-.121,.176,.015,.235,"424831")
    box(n,-.21,.004,-.121,.078,.01,.14,black)
    box(n,-.17,-.152,-.116,.233,.022,.08,gun)
    for z in [-.202,-.044]:
        box(n,-.297,-.106,z,.011,.147,.012,"484b32")
    box(n,-.302,-.038,-.12,.014,.052,.045,gun)
    for i in 10:
        var a=i/9.0
        var x=-.219+.15*a
        var y=.01+.059*a+.039*sin(PI*a)
        cyl(n,x,y,-.118,.008,.083,"887048")
        cyl(n,x,y,-.174,.0078,.029,"6d4c32",2,.001)
        cyl(n,x,y,-.099,.009,.023,gun)
        cyl(n,x,y,-.075,.0088,.004,"957845")
    # Recessed lid, pressed seams and hinge hardware
    box(n,0,.104,-.076,.089,.009,.202,gun)
    for s in [-1,1]:
        box(n,s*.046,.107,-.075,.006,.008,.218,edge)
        box(n,s*.058,.002,-.121,.008,.012,.229,edge)
        for z in [-.229,-.191,-.056,.05]:
            cyl(n,s*.059,.014,z,.009,.009,black,0)
            cyl(n,s*.065,.014,z,.005,.005,edge,0)
        for i in 9:
            box(n,s*.031,.022+.045,-.31-i*.061,.006,.004,.04,"494940")
    for i in 7:
        cyl(n,0,.022,-.924-i*.007,.047,.003,black)
    for i in 3:
        cyl(n,0,.022,-.874-i*.01,.039,.005,gun)
    cyl(n,0,.022,-1.048,.053,.007,edge)
    cyl(n,0,.022,-1.052,.045,.003,"060707")
    for z in [-.232,-.012]:
        box(n,-.21,-.105,z,.153,.175,.006,"3b402c")
    box(n,-.295,-.109,-.122,.009,.133,.125,"363b29")
    for angle in [-.69,.69]:
        box(n,-.3,-.11,-.122,.006,.01,.154,"505339").rotation.x=angle
    for z in [-.213,-.032]:
        for y in [-.17,-.04]:
            cyl(n,-.297,y,z,.005,.007,"797760",0)
    box(n,-.31,-.047,-.12,.01,.058,.032,"474737")
    cyl(n,-.315,-.022,-.12,.007,.055,edge)
    for i in 8:
        var a=i/9.0
        box(n,-.219+.15*a,.013+.059*a+.039*sin(PI*a),-.128,.016,.014,.009,black)
    for x in [-.085,.085]:
        cyl(base,x,-.311,.018,.012,.02,edge,1)
    return {"body":_merge(n,"NH90MG"), "base":_merge(base,"NH90Mount")}

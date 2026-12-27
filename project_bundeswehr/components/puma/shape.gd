extends RefCounted

static var cache := {}

static func paint(color: Color, metal=0.0, glow=0.0):
    var key=[color,metal,glow]
    if cache.has(key): return cache[key]
    var m=StandardMaterial3D.new()
    m.albedo_color=color
    m.metallic=metal
    m.roughness=0.75
    if glow:
        m.emission_enabled=true
        m.emission=color
        m.emission_energy_multiplier=glow
    cache[key]=m
    return m

static func pivot(parent,at:Vector3,label="Pivot"):
    var n=Node3D.new()
    n.name=label
    parent.add_child(n)
    n.position=at
    return n

static func show_mesh(parent,mesh,at,mat=null):
    var n=MeshInstance3D.new()
    parent.add_child(n)
    n.mesh=mesh
    if mat!=null:n.material_override=mat
    n.position=at
    return n

static func box(parent,at,size,mat):
    var m=BoxMesh.new()
    m.size=size
    return show_mesh(parent,m,at,mat)

static func rod(parent,at,r,h,mat,rt=-1.0,seg=12):
    var m=CylinderMesh.new()
    m.top_radius=rt if rt>=0 else r
    m.bottom_radius=r
    m.height=h
    m.rings=1
    m.radial_segments=seg
    return show_mesh(parent,m,at,mat)

static func orb(parent,at,size,mat):
    var m=SphereMesh.new()
    m.radius=0.5
    m.height=1.0
    m.radial_segments=12
    m.rings=6
    var n=show_mesh(parent,m,at,mat)
    n.scale=size
    return n

static func along(node,a:Vector3,b:Vector3,r=1.0):
    var y=(b-a).normalized()
    if y.length_squared()<0.5:y=Vector3.UP
    var x=y.cross(Vector3.FORWARD if abs(y.z)<0.98 else Vector3.RIGHT).normalized()
    node.transform=Transform3D(Basis(x*r,y*maxf(0.0001,a.distance_to(b)),x.cross(y)*r),(a+b)*0.5)

static func beam(parent,a,b,radius,mat,top=-1.0,seg=10):
    var n=rod(parent,Vector3.ZERO,radius,1.0,mat,top,seg)
    along(n,a,b)
    return n

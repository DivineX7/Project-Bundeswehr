extends SceneTree
const DIR = "res://../project_bundeswehr/components/pzh2000/"
const PIVOT = Vector2(-2.25,2.489)
const SCALE = 96.0
const ANGLE = -0.5
var img=Image.create_empty(1060,670,false,Image.FORMAT_RGBA8)
func point(p:Vector3,cannon:bool):
    var q=Vector2(p.z,p.y)
    if cannon:
        var rel=q-PIVOT
        rel.y*=1.6 if rel.x>1.55 else 1.0
        q=PIVOT+rel.rotated(-ANGLE)
    return Vector2((q.x+5.88)*SCALE,658-q.y*SCALE)
func triangle(a,b,c):
    var pts=[a,b,c]
    for y in range(maxi(0,ceili(min(a.y,b.y,c.y))),mini(img.get_height(),ceili(max(a.y,b.y,c.y)))):
        var left=INF
        var right=-INF
        for i in 3:
            var u=pts[i]
            var v=pts[(i+1)%3]
            if (u.y<=y)==(v.y<=y): continue
            var x=lerpf(u.x,v.x,(y-u.y)/(v.y-u.y))
            left=minf(left,x)
            right=maxf(right,x)
        if right>=left:
            img.fill_rect(Rect2i(floori(left),y,ceili(right)-floori(left)+1,1),Color.WHITE)
func _initialize():
    call_deferred("run")
func run():
    var doc=GLTFDocument.new()
    var state=GLTFState.new()
    var folder=ProjectSettings.globalize_path(DIR).simplify_path()
    var err=doc.append_from_file(folder.path_join("PzH2000.glb"),state)
    assert(err==OK)
    var art=doc.generate_scene(state)
    root.add_child(art)
    var centers=[]
    for m in art.find_children("*","MeshInstance3D",true,false):
        var key=str(m.get_parent().name)
        if key.begins_with("antenna"): continue
        if key.begins_with("wheel") and key.substr(5).to_int() in range(2,9):
            centers.append(point(m.global_transform*m.get_aabb().get_center(),false))
        var vertices=m.mesh.get_faces()
        var gun=key.contains("cannon")
        for i in range(0,vertices.size(),3):
            triangle(point(m.global_transform*vertices[i],gun),point(m.global_transform*vertices[i+1],gun),point(m.global_transform*vertices[i+2],gun))
    for center in centers:
        for x in range(-28,29):
            for y in range(-28,29):
                if x*x+y*y<26*26:
                    img.set_pixelv(Vector2i(center)+Vector2i(x,y),Color(1,1,1,0))
    var rect=img.get_used_rect()
    print(rect, centers)
    var mark=img.get_region(rect)
    mark.fix_alpha_edges()
    mark.resize(256,roundi(256.0*rect.size.y/rect.size.x),Image.INTERPOLATE_LANCZOS)
    print(mark.save_png(folder.path_join("PzH2000-Mark.png")))
    var preview=Image.create_empty(348,190,false,Image.FORMAT_RGBA8)
    preview.fill(Color("252629"))
    preview.blend_rect(mark,Rect2i(Vector2i.ZERO,mark.get_size()),Vector2i(12,12))
    mark.generate_mipmaps()
    mark.resize(52,31,Image.INTERPOLATE_TRILINEAR)
    preview.blend_rect(mark,Rect2i(Vector2i.ZERO,mark.get_size()),Vector2i(280,76))
    preview.save_png(ProjectSettings.globalize_path("res://pzh2000-preview.png"))
    quit()

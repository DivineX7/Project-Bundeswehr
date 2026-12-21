extends RefCounted

# The PARS file faces +X. Centre its mast on the flight model's vertical axis.
func build(source):
    var root := Node3D.new()
    root.name = "TigerUHT"
    root.add_child(source)
    source.rotation.y = PI/2
    source.position = Vector3(.048,.031,-.178)
    var main = source.find_child("Helice_Ls_1_3",true,false)
    var tail = source.find_child("Helice_Ls_2_6",true,false)
    var outer = source.find_child("Mistral_21",true,false)
    if not main or not tail or not outer or not source.find_child("Pars_22",true,false):
        root.free()
        return null
    outer.visible = false
    matte_intakes(source)
    # Rotate about the aircraft axes, independent of the importer's FBX transforms.
    for blade in [main,tail]:
        var pose = blade.transform
        var parent = blade.get_parent()
        while parent != root:
            pose = parent.transform * pose
            parent = parent.get_parent()
        var pivot = joint(root,"MainRotor" if blade==main else "TailRotor",pose.origin)
        blade.owner = null
        for child in blade.find_children("*","",true,false):
            child.owner = null
        blade.get_parent().remove_child(blade)
        pivot.add_child(blade)
        blade.transform = Transform3D(pose.basis,Vector3.ZERO)
    var olive = paint("414931")
    var edge = paint("575d44")
    var gunmetal = paint("222729")
    var steel = paint("393e3d")
    var black = paint("0a0c0e")
    var nickel = paint("696b60")
    var amber = paint("bc812c")
    var pod_body = joint(root,"PodL",Vector3(-2,1.30,-.24))
    # A narrow suspension rail over the two load bands.
    box(pod_body,Vector3(0,.35,0),Vector3(.125,.13,.69),olive)
    box(pod_body,Vector3(0,.27,0),Vector3(.106,.06,.86),steel)
    tube(pod_body,0,.219,1.48,olive)
    for side in [-1,1]:
        var z = side*.34
        box(pod_body,Vector3(0,.237,z),Vector3(.152,.065,.09),olive)
        tube(pod_body,z,.226,.069,steel)
        tube(pod_body,z,.228,.045,edge)
        tube(pod_body,side*.714,.222,.019,black)
        tube(pod_body,side*.75,.227,.062,steel)
        tube(pod_body,side*.773,.229,.009,nickel)
        tube(pod_body,side*.783,.218,.01,gunmetal)
        tube(pod_body,side*.787,.209,.008,steel)
        for hand in [-1,1]:
            box(pod_body,Vector3(hand*.228,.004,z),Vector3(.014,.059,.074),gunmetal)
            box(pod_body,Vector3(hand*.236,.004,z),Vector3(.008,.025,.048),nickel)
            # Inspection panel, identification plate and faded warning stripe.
            box(pod_body,Vector3(hand*.218,0,z*1.52),Vector3(.007,.078,.162),steel)
            box(pod_body,Vector3(hand*.222,0,z*1.52),Vector3(.004,.064,.148),olive)
    tube(pod_body,-.676,.22,.016,amber)
    for hand in [-1,1]:
        box(pod_body,Vector3(hand*.219,0,0),Vector3(.009,.083,.21),gunmetal)
        for i in range(4):
            box(pod_body,Vector3(hand*.225,.022-i*.014,-.02),Vector3(.004,.005,.14-i*.013),nickel)
        box(pod_body,Vector3(hand*.225,0,.071),Vector3(.004,.051,.022),amber)
    bake(pod_body)
    joint(pod_body,"Exit",Vector3(0,0,-.81))
    # A stepped metal lip and dark inset on each opening, instanced together.
    var sleeve = Node3D.new()
    var rim = TorusMesh.new()
    rim.inner_radius = .032
    rim.outer_radius = .04
    rim.rings = 16
    rim.ring_segments = 6
    rim.material = nickel
    part(sleeve,rim,Vector3(0,0,-.013)).rotation.x = PI/2
    var well = cylinder(.033,.019,black)
    well.cap_bottom = false
    well.cap_top = false
    well.flip_faces = true
    part(sleeve,well,Vector3(0,0,-.004)).rotation.x = PI/2
    tube(sleeve,.004,.038,.003,paint("040506"))
    bake(sleeve)
    var bores := MultiMesh.new()
    bores.transform_format = MultiMesh.TRANSFORM_3D
    bores.mesh = sleeve.get_child(0).mesh
    sleeve.free()
    bores.instance_count = 19
    var index = 0
    for ring in range(3):
        var count = maxi(1,ring*6)
        for i in count:
            var a = TAU*i/count
            var at = Vector3(cos(a)*ring*.084,sin(a)*ring*.084,-.796)
            bores.set_instance_transform(index,Transform3D(Basis.IDENTITY,at))
            index += 1
    var face := MultiMeshInstance3D.new()
    face.multimesh = bores
    pod_body.add_child(face)
    var right = pod_body.duplicate()
    right.name = "PodR"
    right.position.x = 2
    root.add_child(right)

    var mount = joint(root,"Chin",Vector3(0,.70,-4.04))
    for band in [[.292,.181,.137,olive],[.231,.186,.024,edge],[.20,.146,.046,black],[.17,.155,.026,steel]]:
        part(mount,cylinder(band[1],band[2],band[3]),Vector3(0,band[0],0))
    bake(mount)
    var gun = joint(mount,"MG",Vector3.ZERO)
    # Twin cheek plates, trunnions and a compact receiver.
    box(gun,Vector3(0,.136,0),Vector3(.243,.056,.205),olive)
    box(gun,Vector3(0,0,.006),Vector3(.141,.138,.574),gunmetal)
    box(gun,Vector3(0,.075,.015),Vector3(.153,.027,.421),steel)
    box(gun,Vector3(0,-.076,.046),Vector3(.111,.036,.299),black)
    for side in [-1,1]:
        box(gun,Vector3(side*.103,.056,0),Vector3(.039,.214,.136),olive)
        box(gun,Vector3(side*.081,-.019,-.163),Vector3(.025,.061,.215),steel)
        for detail in [[.126,.065,.023,steel],[.143,.047,.015,gunmetal],[.154,.025,.012,nickel]]:
            part(gun,cylinder(detail[1],detail[2],detail[3]),Vector3(side*detail[0],0,0)).rotation.z=PI/2
        for z in [-.225,-.115,.118,.218]:
            part(gun,cylinder(.01,.014,nickel),Vector3(side*.092,-.017,z)).rotation.z=PI/2
    box(gun,Vector3(.114,0,.186),Vector3(.097,.157,.181),olive)
    box(gun,Vector3(.114,.077,.186),Vector3(.105,.022,.191),edge)
    box(gun,Vector3(.164,.024,.186),Vector3(.009,.044,.035),steel)
    tube(gun,-.317,.059,.1,black)
    tube(gun,-.489,.043,.294,steel)
    for i in range(7):
        tube(gun,-.383-i*.036,.044,.014,gunmetal)
    tube(gun,-.624,.049,.033,gunmetal)
    tube(gun,-.959,.023,.658,gunmetal)
    tube(gun,-.691,.029,.105,steel)
    tube(gun,-1.273,.029,.043,black)
    tube(gun,-1.329,.034,.078,steel)
    tube(gun,-1.368,.024,.004,black)
    bake(gun)
    joint(gun,"Tip",Vector3(0,0,-1.37))
    return root

# UHT_3 is the woven intake screen shared by both engines.
func matte_intakes(source):
    for node in source.find_children("*","MeshInstance3D",true,false):
        for i in node.get_surface_override_material_count():
            var original = node.get_active_material(i)
            if not original is StandardMaterial3D or original.resource_name != "UHT_3": continue
            var texture = original.albedo_texture
            if not texture: continue
            var image = texture.get_image()
            if image and not image.has_mipmaps() and image.generate_mipmaps()==OK:
                texture = ImageTexture.create_from_image(image)
            var screen = paint("50564f")
            screen.albedo_texture = texture
            screen.cull_mode = original.cull_mode
            screen.roughness = .96
            screen.metallic_specular = .12
            screen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
            node.set_surface_override_material(i,screen)

# Merge rigid details once, sharing geometry and a fine mottled finish across aircraft.
func bake(group):
    var st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for item in group.get_children():
        var data = item.mesh.surface_get_arrays(0)
        var shade = item.mesh.material.albedo_color
        for idx in data[Mesh.ARRAY_INDEX]:
            var pos = item.transform * data[Mesh.ARRAY_VERTEX][idx]
            var normal = item.basis * data[Mesh.ARRAY_NORMAL][idx]
            st.set_normal(normal)
            st.set_color(shade)
            st.set_uv(Vector2(pos.z+pos.x*.47,pos.y+pos.x*.72))
            st.add_vertex(pos)
        item.free()
    st.index()
    if not finish:
        finish = StandardMaterial3D.new()
        finish.vertex_color_use_as_albedo = true
        finish.vertex_color_is_srgb = true
        finish.roughness = .73
        var noise = FastNoiseLite.new()
        noise.frequency = .028
        noise.fractal_octaves = 5
        var image = noise.get_seamless_image(256,256)
        var pixels = image.get_data()
        for i in pixels.size(): pixels[i] = clampi(142+int(pixels[i]*.52),0,255)
        image = Image.create_from_data(256,256,false,Image.FORMAT_L8,pixels)
        image.generate_mipmaps()
        finish.albedo_texture = ImageTexture.create_from_image(image)
        finish.albedo_color = Color(1.18,1.18,1.18)
    st.set_material(finish)
    part(group,st.commit(),Vector3.ZERO)

var finish

func joint(parent,title,at):
    var n := Node3D.new()
    n.name = title
    parent.add_child(n)
    n.position = at
    return n

func paint(hex):
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(hex)
    mat.roughness = .78
    return mat

func part(parent,mesh,at):
    var n := MeshInstance3D.new()
    n.mesh = mesh
    parent.add_child(n)
    n.position = at
    return n

func cylinder(radius,length,mat):
    var mesh := CylinderMesh.new()
    mesh.radial_segments = 16
    mesh.rings = 0
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = length
    mesh.material = mat
    return mesh

func tube(parent,z,radius,length,mat):
    part(parent,cylinder(radius,length,mat),Vector3(0,0,z)).rotation.x = PI/2

func box(parent,at,size,mat):
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh.material = mat
    part(parent,mesh,at)

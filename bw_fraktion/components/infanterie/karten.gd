extends RefCounted

# Cache by source texture, never by tool: a tile can be recycled for another role.
var icons := {}
var patch: Image

func setup(folder: String):
    var data = FileAccess.get_file_as_bytes(folder.path_join("West.dxt1"))
    if data.size()!=873840: return
    var atlas = Image.create_from_data(1024,1280,true,Image.FORMAT_DXT1,data)
    if atlas.decompress()!=OK: return
    patch = atlas.get_region(Rect2i(34,54,92,92))

func icon(source: Texture2D):
    if not source or not patch: return null
    if icons.has(source): return icons[source]
    var image = source.get_image()
    if not image or image.is_empty(): return null
    image = image.duplicate()
    if image.is_compressed() and image.decompress()!=OK: return null
    image.clear_mipmaps()
    image.convert(Image.FORMAT_RGBA8)
    var bounds = image.get_used_rect()
    if not bounds.has_area(): return null
    # Mirror the same West uniform patch as the HUD shader. Preserve the cutout,
    # weapon details and neutral shadows. The native picture may have its own shader.
    var xs = _coordinates(image.get_width())
    var ys = _coordinates(image.get_height())
    for y in range(bounds.position.y,bounds.end.y):
        for x in range(bounds.position.x,bounds.end.x):
            var c = image.get_pixel(x,y)
            if c.a==0: continue
            var sand = smoothstep(.012,.088,c.r-c.b)*(1.-smoothstep(.10,.22,c.r-c.g))
            var weight = maxf(sand,smoothstep(.025,.13,c.b-maxf(c.r,c.g)))
            if weight<=0: continue
            var cloth = patch.get_pixel(xs[x],ys[y])
            var tint = Color(.66,.82,.49).lerp(cloth*2.15,.65)
            var light = c.r*.30+c.g*.58+c.b*.12
            var out = c.lerp(tint*light,weight)
            out.a = c.a
            image.set_pixel(x,y,out)
    image.generate_mipmaps()
    var result = ImageTexture.create_from_image(image)
    icons[source] = result
    return result

func _coordinates(size: int):
    var values = PackedInt32Array()
    for i in size:
        values.append(mini(91,int(92*absf(fposmod((i+.5)*1.65/size,1.)*2.-1.))))
    return values

# Assemble the six-man portrait from the game's own transparent infantry
# cutouts. Keep it separate from the cache of native single-soldier cards.
func guard_portrait(bar):
    var standing = icon(bar._texture_for(CommandLayer.Tool.RIFLEMAN))
    var kneeling = icon(bar._texture_for(CommandLayer.Tool.MARKSMAN))
    if not standing: return null
    var canvas = Image.create(512,424,false,Image.FORMAT_RGBA8)
    var poses = []
    for source in [standing,kneeling if kneeling else standing]:
        var image = source.get_image()
        image.clear_mipmaps()
        poses.append(image.get_region(image.get_used_rect()))
    # Pose, foot position, height and facing. Draw the back rank first.
    for slot in [[0,269,246,169,0],[0,174,278,182,1],[0,342,274,184,0],
                 [0,241,340,205,1],[1,123,354,155,1],[1,381,349,160,0]]:
        var figure = poses[slot[0]].duplicate()
        var width = roundi(float(figure.get_width())*slot[3]/figure.get_height())
        figure.resize(width,slot[3],Image.INTERPOLATE_LANCZOS)
        if slot[4]: figure.flip_x()
        canvas.blend_rect(figure,Rect2i(Vector2i.ZERO,figure.get_size()),
            Vector2i(slot[1]-floori(width*0.5),slot[2]-slot[3]))
    canvas.generate_mipmaps()
    return ImageTexture.create_from_image(canvas)

# Native infantry mark inside a shield, in the same alpha-only palette
# as Defilade's tactical symbols. Team colours are applied by the HUD.
func guard_mark():
    var stock=UnitFigures.texture(Faction.Kind.BLUE,&"rifles")
    if not stock:return null
    var rifles=stock.get_image()
    if not rifles:return null
    if rifles.is_compressed() and rifles.decompress()!=OK:return null
    rifles.clear_mipmaps()
    rifles.convert(Image.FORMAT_RGBA8)
    var badge=Image.create(260,192,false,Image.FORMAT_RGBA8)
    var outer=PackedVector2Array([Vector2(130,1),Vector2(227,24),Vector2(222,108),
        Vector2(198,146),Vector2(130,191),Vector2(62,146),Vector2(38,108),Vector2(33,24)])
    var inner=PackedVector2Array([Vector2(130,17),Vector2(211,36),Vector2(206,103),
        Vector2(187,134),Vector2(130,172),Vector2(73,134),Vector2(54,103),Vector2(49,36)])
    for y in 192:
        for x in range(33,228):
            var p=Vector2(x,y)
            if Geometry2D.is_point_in_polygon(p,outer) and not Geometry2D.is_point_in_polygon(p,inner):
                badge.set_pixel(x,y,Color.WHITE)
    rifles.resize(132,94,Image.INTERPOLATE_LANCZOS)
    badge.blend_rect(rifles,Rect2i(Vector2i.ZERO,rifles.get_size()),Vector2i(64,41))
    badge.resize(130,96,Image.INTERPOLATE_LANCZOS)
    badge.fix_alpha_edges()
    badge.generate_mipmaps()
    return ImageTexture.create_from_image(badge)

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

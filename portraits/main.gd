extends Node

# Use the vehicle mods' own portraits. Do not change their shop textures or ammo data.
const SOURCES = {
    "pzh2000_test":"photo", "mars":"icon", "dingo":"icon", "fuchs":"portrait",
    "patria":"icon", "zetros":"icon", "nh90":"photo", "tiger":"portrait",
    "marder_test":"icon", "tornado":"icon"
}
var api
var providers := {}
var portraits := {}
var panel
var card
var picture
var vehicle_id := 0
var active_texture
var prior_texture
var prior_region
var prior_mask
var group_rows := {}
var roster
const FULL_MASK = Vector4(0,0,1,1)

func _mod_init(service):
    api = service
    process_priority = 1500

func _provider(key):
    var provider = providers.get(key)
    if not is_instance_valid(provider):
        provider = get_parent().get_node_or_null("Mod_bundeswehr_"+key)
        providers[key] = provider
    return provider

# Group rows are built independently of the single-vehicle photo. Match the
# actual replacement by instance ID, even when two vehicles share a base class.
func _group_title(v) -> String:
    if not is_instance_valid(v) or v.get("dead") or v.has_meta("bw_unit_id"): return ""
    var id = v.get_instance_id()
    for key in SOURCES:
        var mod = _provider(key)
        if not is_instance_valid(mod): continue
        if key=="marder_test":
            var display = mod.get("_display")
            if not is_instance_valid(display): continue
            if mod._rigs.has(id): return display.TITLE
            if mod._leopards.has(id):
                if v.get("kind")==display.LEO_KIND: return display.LEO
                if mod._is_gepard(v): return "Gepard"
            continue
        if key=="tornado": continue
        var rigs = mod.get("rigs")
        if not rigs is Dictionary or not rigs.has(id): continue
        if key=="fuchs" and rigs[id].get("ammo",false): return ""
        if key=="mars": return "MARS"
        return mod.TITLE
    var digger = _provider("digger")
    if is_instance_valid(digger) and digger.painted.has(id): return "Digger"
    return ""

func _restore_row(saved):
    if saved.row.get("body")==saved.body and saved.row.get("name")==saved.title:
        saved.row.name = saved.original

func _sync_group(d):
    var widget = d.get("_roster") if is_instance_valid(d) else null
    var rows = widget.get("rows") if is_instance_valid(widget) else null
    var current := {}
    var changed = false
    if rows is Array and d.get("_hulls") is Array and d._hulls.size()>1:
        for row in rows:
            if not row is Dictionary or not row.get("hull",false): continue
            var body = row.get("body")
            if not is_instance_valid(body) or not row.get("name") is String: continue
            var id = body.get_instance_id()
            var title = _group_title(body)
            if title.is_empty(): continue
            var saved = group_rows.get(id)
            if saved and is_same(saved.row,row) and row.name==saved.title and saved.title==title:
                current[id] = saved
                continue
            if row.name==title: continue
            current[id] = {"row":row,"body":body,"original":row.name,"title":title}
            row.name = title
            changed = true
    for id in group_rows:
        if not current.has(id) or not is_same(current[id].row,group_rows[id].row):
            _restore_row(group_rows[id])
            changed = true
    if changed:
        if is_instance_valid(roster) and roster!=widget: roster.queue_redraw()
        if is_instance_valid(widget): widget.queue_redraw()
    group_rows = current
    roster = widget if not current.is_empty() else null

func _source(v):
    var id = v.get_instance_id()
    for key in SOURCES:
        var mod = _provider(key)
        if not is_instance_valid(mod): continue
        if key=="marder_test":
            var display = mod.get("_display")
            if not is_instance_valid(display): continue
            if mod._rigs.has(id): return display.icon
            if mod._leopards.has(id) and v.get("kind")==display.LEO_KIND: return display.leo_icon
            if mod._leopards.has(id) and mod._is_gepard(v):
                return display.native_icon(display.GEPARD_TOOL)
            var digger = _provider("digger")
            if is_instance_valid(digger) and digger.painted.has(id):
                return display.native_icon(display.DIGGER_TOOL)
            continue
        if key=="tornado":
            if mod.replacements.has(id): return mod.icon
            continue
        var rigs = mod.get("rigs")
        if not rigs is Dictionary or not rigs.has(id): continue
        if key=="fuchs" and rigs[id].get("ammo",false): return mod.ammo_portrait
        return mod.get(SOURCES[key])
    return null

func _fit(source: Texture2D):
    if portraits.has(source): return portraits[source]
    # Three times the 160 x 104 card size keeps the portrait sharp at high UI scales.
    var image = source.get_image()
    if not image or image.is_empty(): return null
    image = image.duplicate()
    if image.is_compressed() and image.decompress()!=OK: return null
    image.clear_mipmaps()
    image.convert(Image.FORMAT_RGBA8)
    var bounds = image.get_used_rect()
    if not bounds.has_area(): return null
    image = image.get_region(bounds)
    var ratio = minf(448.0/bounds.size.x,280.0/bounds.size.y)
    var size = Vector2i((Vector2(bounds.size)*ratio).round()).maxi(1)
    image.fix_alpha_edges()
    image.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
    var canvas = Image.create(480,312,false,Image.FORMAT_RGBA8)
    canvas.blit_rect(image,Rect2i(Vector2i.ZERO,size),(canvas.get_size()-size)/2)
    canvas.fix_alpha_edges()
    canvas.generate_mipmaps()
    var result = ImageTexture.create_from_image(canvas)
    portraits[source] = result
    return result

func _release():
    if is_instance_valid(picture):
        if picture.draw.is_connected(_on_draw): picture.draw.disconnect(_on_draw)
        if picture.get("tex")==active_texture:
            picture.tex = prior_texture
            picture.region = prior_region
            picture.queue_redraw()
        if picture.material is ShaderMaterial and picture.material.get_shader_parameter("region")==FULL_MASK:
            picture.material.set_shader_parameter("region",prior_mask)
    panel = null
    card = null
    picture = null
    active_texture = null
    prior_texture = null
    prior_region = null
    prior_mask = null
    vehicle_id = 0

func _selected(d):
    if not is_instance_valid(d) or not d.get("_hulls") is Array or d._hulls.size()!=1: return null
    var v = d._hulls[0]
    return v if is_instance_valid(v) and not v.get("dead") else null

func _on_draw():
    var v = _selected(panel)
    if v and v.get_instance_id()==vehicle_id and panel.get("_hull_card")==card:
        _paint(false)

func _paint(redraw):
    # HullCard.show_hull updates its child independently of vm.photo.
    # The stock crop is a normalized UV rectangle, not a pixel rectangle.
    var region = Rect2(Vector2.ZERO,Vector2.ONE)
    # Keep the native edge fade in sync with the new texture coordinates.
    if picture.material is ShaderMaterial:
        var mask = picture.material.get_shader_parameter("region")
        if mask!=FULL_MASK:
            prior_mask = mask
            picture.material.set_shader_parameter("region",FULL_MASK)
    if picture.tex==active_texture and picture.region==region: return
    if picture.tex!=active_texture:
        prior_texture = picture.tex
        if prior_region==null or picture.region!=region:
            prior_region = picture.region
    picture.tex = active_texture
    picture.region = region
    if redraw: picture.queue_redraw()

func _sync(d):
    _sync_group(d)
    var v = _selected(d)
    var c = d.get("_hull_card") if v else null
    var p = c.get("_photo") if is_instance_valid(c) and c.is_visible_in_tree() else null
    if not p is Control or not "tex" in p or not p.get("region") is Rect2:
        _release()
        return
    if p!=picture or v.get_instance_id()!=vehicle_id or panel!=d:
        _release()
        var source = _source(v)
        if not source is Texture2D: return
        active_texture = _fit(source)
        if not active_texture: return
        panel = d
        card = c
        picture = p
        vehicle_id = v.get_instance_id()
        picture.draw.connect(_on_draw)
    _paint(true)

func _process(_dt):
    if not api: return
    var game = api.get_game() if api.is_in_match() and not api.is_online_mp() else null
    var cmd = game.get("command") if is_instance_valid(game) else null
    _sync(cmd.get("_dossier") if is_instance_valid(cmd) else null)

func _mod_unload():
    _sync_group(null)
    _release()
    providers.clear()
    portraits.clear()
    api = null

func _exit_tree():
    _mod_unload()

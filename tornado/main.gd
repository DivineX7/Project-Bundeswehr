extends Node

const AIRFRAME = "res://Assets/Vehicles/A10/a10.scn"
var template: Node3D
var replacements := {}
var api
var game
var icon: Texture2D
var cards := {}
var scan_delay := 0.0

func _mod_init(mod_api):
    api = mod_api
    template = api.load_gltf("Tornado.glb")
    if not template:
        api.log_warn("Tornado.glb fehlt oder ist ungültig. A-10 bleibt sichtbar.")
        return
    template.name = "BundeswehrTornado"
    # GLB nose is +X. Match the stock -Z heading and centre the fuselage.
    template.rotation.y = PI / 2.0
    template.scale = Vector3.ONE * (16.83 / 165.7162)
    template.position.z = -0.3643
    get_tree().node_added.connect(_added)
    process_priority = 1020
    var bridge = api.load_script("game.gd")
    var image = Image.load_from_file(api.mod_dir.path_join("Tornado-Icon.png"))
    if bridge and image and not image.is_empty():
        game = bridge.new()
        image.generate_mipmaps()
        icon = ImageTexture.create_from_image(image)

func _process(delta):
    if not icon: return
    scan_delay -= delta
    if scan_delay <= 0:
        scan_delay = 0.1
        var scene = api.get_game()
        var cmd = scene.get("command") if is_instance_valid(scene) else null
        var bar = cmd.get("_rts_sidebar") if is_instance_valid(cmd) and game.west(cmd.team) else null
        var grid = bar.get("_grid") if is_instance_valid(bar) else null
        _scan(grid.get_children() if is_instance_valid(grid) else [])
    # The sidebar can reset the picture and label independently on update_view.
    for tile in cards:
        if not is_instance_valid(tile): continue
        var old = cards[tile]
        if tile.tool != old.tool or tile.label not in [old.label, old.title]: continue
        var pic = tile.get("_image")
        if tile.label == old.title and tile.texture == icon and (not pic is TextureRect or pic.texture == icon):
            continue
        tile.label = old.title
        tile.texture = icon
        if pic is TextureRect: pic.texture = icon
        _redraw(tile)

func _redraw(tile):
    if tile.get("_face") is CanvasItem: tile._face.queue_redraw()
    tile.queue_redraw()

func _scan(tiles):
    for tile in cards.keys():
        var old = cards[tile]
        if is_instance_valid(tile):
            var same = tile.tool == old.tool and tile.label in [old.label, old.title]
            if same and tile in tiles: continue
            if same: tile.label = old.label
            if tile.texture == icon: tile.texture = old.texture
            var pic = tile.get("_image")
            if pic is TextureRect and pic.texture == icon: pic.texture = old.picture
            _redraw(tile)
        cards.erase(tile)
    for tile in tiles:
        if cards.has(tile) or not tile is Control or not tile.get("label") is String: continue
        var title = tile.label.strip_edges().to_upper()
        var gun_strike = title in ["A-10 STRIKE", "A10 STRIKE"]
        if not gun_strike and title not in ["AIR STRIKE", "MINE DROP", "NAPALM"]: continue
        if not "texture" in tile: continue
        var pic = tile.get("_image")
        cards[tile] = {
            "tool": tile.tool, "label": tile.label, "texture": tile.texture,
            "picture": pic.texture if pic is TextureRect else null,
            "title": "GUN STRIKE" if gun_strike else tile.label
        }

func _added(node: Node):
    if node is Node3D and node.scene_file_path == AIRFRAME:
        _dress.call_deferred(node)

func _dress(plane):
    if not is_instance_valid(plane) or not plane.is_inside_tree() or not template:
        return
    var body = plane.get_node_or_null("Body") as Node3D
    var stores = plane.get_node_or_null("Stores") as Node3D
    if not body or not body.visible or plane.has_node("BundeswehrTornado"):
        return
    var art = template.duplicate()
    plane.add_child(art)
    body.hide()
    var had_stores = stores != null and stores.visible
    if had_stores:
        stores.hide()
    var id = plane.get_instance_id()
    replacements[id] = [body, stores, had_stores, art]
    plane.tree_exiting.connect(_restore.bind(id), CONNECT_ONE_SHOT)

func _restore(id):
    if not replacements.has(id):
        return
    var old = replacements[id]
    replacements.erase(id)
    if is_instance_valid(old[0]):
        old[0].show()
    if old[2] and is_instance_valid(old[1]):
        old[1].show()
    if is_instance_valid(old[3]):
        old[3].hide()
        old[3].queue_free()

func _mod_unload():
    _scan([])
    icon = null
    if get_tree().node_added.is_connected(_added):
        get_tree().node_added.disconnect(_added)
    for id in replacements.keys():
        _restore(id)
    if is_instance_valid(template):
        template.free()

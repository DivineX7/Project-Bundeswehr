extends Node

const AIRFRAME = "res://Assets/Vehicles/A10/a10.scn"
var template: Node3D
var replacements := {}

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

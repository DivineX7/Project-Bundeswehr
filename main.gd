extends Node

# Original DefiladeSE order (priority, then ID). Portraits depend on the vehicles.
const PARTS = [
    "marder_test", "fuchs", "patria", "digger", "dingo", "infanterie",
    "tiger", "nh90", "zetros", "pzh2000_test", "tornado", "mars", "portraits", "units"
]

func _mod_init(api):
    var scripts := {}
    for key in PARTS:
        var entry = api.load_script(key + "/main.gd")
        if entry == null:
            api.log_error("Bundeswehr: Fehler beim Laden von " + key)
            return
        scripts[key] = entry

    for key in PARTS:
        # Keep asset paths local, but let SE own all events and settings under one ID.
        var service = api.get_script().new(api.get_se(), api.mod_id, api.mod_dir.path_join(key), api.manifest)
        var part = scripts[key].new()
        part.name = "Mod_bundeswehr_" + key
        add_child(part)
        part._mod_init(service)
    api.log_info("Bundeswehr: %d Module initialisiert." % get_child_count())

func _mod_unload():
    var parts := get_children()
    parts.reverse()
    for part in parts:
        part._mod_unload()
        part.process_mode = Node.PROCESS_MODE_DISABLED

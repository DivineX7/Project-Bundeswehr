extends Node

# Original DefiladeSE order (priority, then ID). Portraits depend on the vehicles.
const PARTS = [
    "marder_test", "fuchs", "patria", "digger", "dingo", "infanterie",
    "tiger", "nh90", "zetros", "pzh2000_test", "tornado", "mars", "portraits", "units"
]

const REPO_URL = "https://github.com/DivineX7/Defilade-Bundeswehr"
const RELEASE_URL = REPO_URL + "/releases/latest"
const ISSUES_URL = REPO_URL + "/issues"

func _mod_init(api):
    _register_info(api)
    var scripts := {}
    for key in PARTS:
        var entry = api.load_script(key + "/main.gd")
        if entry == null:
            api.log_error("Bundeswehr: Failed to load " + key)
            return
        scripts[key] = entry

    for key in PARTS:
        # Keep asset paths local, but let SE own all events and settings under one ID.
        var service = api.get_script().new(api.get_se(), api.mod_id, api.mod_dir.path_join(key), api.manifest)
        var part = scripts[key].new()
        part.name = "Mod_bundeswehr_" + key
        add_child(part)
        part._mod_init(service)
    api.log_info("Bundeswehr: %d modules initialized." % get_child_count())

func _register_info(api):
    api.register_setting("github", {
        "type": "action", "label": "Get latest version", "description": RELEASE_URL,
        "callback": func(_pressed): OS.shell_open(RELEASE_URL)
    })
    api.register_setting("issues", {
        "type": "action", "label": "Report a bug", "description": ISSUES_URL,
        "callback": func(_pressed): OS.shell_open(ISSUES_URL)
    })

func _mod_unload():
    var parts := get_children()
    parts.reverse()
    for part in parts:
        part._mod_unload()
        part.process_mode = Node.PROCESS_MODE_DISABLED

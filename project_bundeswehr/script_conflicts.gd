extends RefCounted

const PAD_META := &"bosch_pad_callin_hook"

# Only loaded for a non-stock RTS setup. Retain the compiled outer script
# across matches, never a game node or a faction session.
var cache := {}
var details := ""

func compose(catalog: GDScript, changes: Dictionary, api):
    var scripts := {}
    var sources := {}
    for slot in changes:
        scripts[slot] = changes[slot].script
    details = describe(scripts, api.get_se().mods, sources)
    var source := catalog.source_code
    var key = [source, scripts]
    var bindings := {}
    var pad_file: FileAccess
    for slot in changes:
        var spec = changes[slot]
        var active = spec.script
        if not active is GDScript or not _compatible(active, spec.base):
            return _reject(api, slot + " is not a compatible GDScript")
        if not sources.has(slot):
            return _reject(api, slot + " has no unique loaded owner")
        var origin = sources[slot]
        var path = origin.path
        var owner = origin.owner
        if origin.get("pad", false):
            var game = api.get_game()
            var net = game.get("supply") if game else null
            if spec.name!="SupplyNet" or active.get_base_script()!=spec.base or not is_instance_valid(net) \
                    or net.get_script()!=active or not net.has_meta(PAD_META) or net.get_meta(PAD_META)!=active:
                return _reject(api, slot + " has no matching live helipad hook")
            if cache.has(key):continue
            # Bosch generates this subclass in memory. Godot needs a readable
            # path to parse extends, even when the live script is cached there.
            # The temporary file is automatically removed on every return.
            pad_file = FileAccess.create_temp(FileAccess.READ_WRITE, "pb_pad_", "gd")
            if not pad_file:return _reject(api, slot + " could not bind the helipad hook")
            pad_file.store_string(active.source_code)
            pad_file.flush()
            path = pad_file.get_path_absolute()
        if path.is_empty() or not FileAccess.file_exists(path) or not owner.has_source_code():
            return _reject(api, slot + " has no readable base script")
        if ResourceLoader.has_cached(path) and ResourceLoader.get_cached_ref(path)!=owner:
            return _reject(api, slot + " has another script at the same path")
        if not owner.resource_path.is_empty() and owner.resource_path!=path:
            return _reject(api, slot + " has a different resource path")
        if not bindings.has(path):
            var file := FileAccess.get_file_as_string(path).trim_prefix("\ufeff")
            if file.replace("\r\n","\n")!=owner.source_code.replace("\r\n","\n"):
                return _reject(api, slot + " source changed since mod loading")
            bindings[path] = owner
        elif bindings[path]!=owner:
            return _reject(api, slot + " has conflicting script owners")
        var header = "class %s extends %s:" % [spec.hook,spec.name]
        var parent = JSON.stringify(path) + origin.inner.replace("::",".")
        if source.count(header)!=1:return _reject(api, "Unknown catalog hook " + spec.hook)
        source = source.replace(header, "class %s extends %s:" % [spec.hook,parent])

    # F9 can unload a mod between matches. Revalidate ownership even on reuse.
    if cache.has(key):return cache[key]

    # SE compiles scripts without paths. Give the parser a temporary reference
    # to the live entry instead of loading a second copy of the other mod.
    var temporary := []
    for path in bindings:
        var owner = bindings[path]
        if owner.resource_path.is_empty():
            owner.resource_path = path
            temporary.append(owner)
    var merged := GDScript.new()
    merged.source_code = source
    var status := merged.reload(false)
    for owner in temporary:
        owner.resource_path = ""
    if status!=OK:return _reject(api, "Could not compile the combined catalog")
    var classes := merged.get_script_constant_map()
    for slot in changes:
        var spec = changes[slot]
        var hook = classes.get(spec.hook)
        if not hook or hook.get_base_script()!=spec.script:
            return _reject(api, slot + " resolved to a different script instance")
    cache[key] = merged
    return merged

func _reject(api, reason: String):
    api.log_error("Incompatible purchase or AI logic. The Bundeswehr is disabled for this match. " + details + " | " + reason)
    return null

static func _compatible(script: Script, stock: Script) -> bool:
    var current = script
    while current and current!=stock:
        for field in current.get_script_property_list():
            if field.name=="bw":return false
        for method in current.get_script_method_list():
            if method.name=="_init" and method.args.size()>method.default_args.size():return false
        current = current.get_base_script()
    return current==stock

static func describe(conflicts: Dictionary, mods: Dictionary, sources: Dictionary = {}) -> String:
    var labels := PackedStringArray()
    for slot in conflicts:
        var active = conflicts[slot]
        var matches := _matches(active, mods) if active else []
        if matches.size()==1:sources[slot] = matches[0]
        labels.append("%s -> %s" % [slot, _source(active, matches)])
    return " | ".join(labels)

static func _source(script: Script, matches: Array) -> String:
    if not script:
        return "script=missing, mod=unknown"
    var labels := PackedStringArray()
    for match_info in matches:
        labels.append(match_info.label)
    if labels.size()==1:return labels[0]
    if labels.size()>1:return "ambiguous source [" + " / ".join(labels) + "]"
    return "script=%s, mod=unknown" % (script.resource_path if not script.resource_path.is_empty() else str(script))

static func _matches(script: Script, mods: Dictionary) -> Array:
    var path := _path(script.resource_path)
    var matches := []
    for id in mods:
        var mod = mods[id]
        if mod.get("status") != "loaded":continue
        var manifest = mod.get("manifest", {})
        var entry = mod.get("script")
        var file := str(manifest.get("entry", "main.gd"))
        var folder := _path(mod.get("dir", ""))
        var owner = entry
        var suffix := ""
        var pad := false
        if script != entry:
            if path.is_empty():
                var inner := _inner_class(entry, script, {})
                if not inner.is_empty():
                    suffix = "::" + inner
                else:
                    file = _pad_source(id, mod, script)
                    if file.is_empty():continue
                    owner = script
                    pad = true
            else:
                if folder.is_empty():continue
                var prefix := folder.trim_suffix("/") + "/"
                var start := path.left(prefix.length())
                if start != prefix and (OS.get_name() != "Windows" or start.nocasecmp_to(prefix) != 0):continue
                file = path.substr(prefix.length())
                owner = script
        var label = "script=%s, mod=%s (%s v%s)" % [
            file + ("::pad_hook_tick" if pad else suffix), manifest.get("name", id), id, manifest.get("version", "?")]
        matches.append({"label":label, "owner":owner, "inner":suffix, "pad":pad,
            "path":folder.path_join(file).simplify_path() if not folder.is_empty() else ""})
    return matches

# All six helicopter mods share the same marker. Only the module holding
# this exact script and its original base can identify the active hook.
static func _pad_source(id: String, mod: Dictionary, script: Script) -> String:
    if not id.begins_with("bosch") or not script is GDScript:return ""
    var holder = mod.get("instance")
    if not is_instance_valid(holder) or holder.get_script()!=mod.get("script"):return ""
    var file = mod.get("manifest", {}).get("entry", "main.gd")
    if id=="boschs_mi28nm":
        holder = holder.get("train")
        file = "mi28_train.gd"
    elif id=="bosch_mi24" and holder.get("_pad_hook")!=script:
        for node in mod.get("nodes", []):
            if is_instance_valid(node) and node.name==&"Mod_bosch_mi24v":
                holder = node
                file = "mi24v/main.gd"
                break
    if not is_instance_valid(holder) or holder.get("_pad_hook")!=script:return ""
    var base = script.get_base_script()
    if not base or holder.get("_pad_hook_base")!=base:return ""
    var constants = holder.get_script().get_script_constant_map()
    var template = constants.get("PAD_HOOK_SRC", "")
    if constants.get("PAD_HOOK_META")!=PAD_META or not template is String or template.is_empty():return ""
    if not script.has_source_code() or script.source_code!=template.replace("%s",base.resource_path):return ""
    return file

static func _path(file: String) -> String:
    if file.is_empty():return ""
    return ProjectSettings.globalize_path(file.replace("\\", "/")).simplify_path()

# DefiladeSE compiles entry points in memory without a resource_path.
# Compare class objects by identity, even when two mods use the same class name.
static func _inner_class(entry: Script, wanted: Script, seen: Dictionary) -> String:
    if not entry or seen.has(entry):return ""
    seen[entry] = true
    var constants := entry.get_script_constant_map()
    for key in constants:
        var child = constants[key]
        if not child is GDScript or not child.resource_path.is_empty():continue
        if child == wanted:return str(key)
        var nested := _inner_class(child, wanted, seen)
        if not nested.is_empty():return str(key) + "::" + nested
    return ""

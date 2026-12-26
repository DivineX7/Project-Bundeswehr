extends RefCounted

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
    var bindings := {}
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
    var key = [source, scripts]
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
        if script != entry:
            if path.is_empty():
                var inner := _inner_class(entry, script, {})
                if inner.is_empty():continue
                suffix = "::" + inner
            else:
                if folder.is_empty():continue
                var prefix := folder.trim_suffix("/") + "/"
                var start := path.left(prefix.length())
                if start != prefix and (OS.get_name() != "Windows" or start.nocasecmp_to(prefix) != 0):continue
                file = path.substr(prefix.length())
                owner = script
        var label = "script=%s, mod=%s (%s v%s)" % [
            file + suffix, manifest.get("name", id), id, manifest.get("version", "?")]
        matches.append({"label":label, "owner":owner, "inner":suffix,
            "path":folder.path_join(file).simplify_path() if not folder.is_empty() else ""})
    return matches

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

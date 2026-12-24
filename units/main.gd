extends Node

var api
var registry
var sandbox
var models := {}
var rules
var icons := {}
var buttons := {}
var cooldown := 0.0
var battle
var pending := {}
var failed := ""

func _mod_init(service):
    api = service
    var catalog = api.load_script("registry.gd")
    var adapter = api.load_script("factory.gd")
    var model = api.load_script("wiesel/chassis.gd")
    var balance = api.load_script("../marder_test/balance.gd")
    if not catalog or not adapter or not model or not balance:
        api.log_error("Zusatzfahrzeuge konnten nicht geladen werden.")
        set_process(false)
        return
    registry = catalog.new()
    rules = adapter.new()
    for variant in ["mk20","tow"]:
        var entry = api.load_script("wiesel/"+variant+".gd")
        if not entry:
            api.log_error("Missing Wiesel variant: "+variant)
            continue
        var chassis = model.new()
        chassis.setup(api,balance.new(),variant=="tow")
        var spec = entry.new().definition(chassis)
        if register_vehicle(spec):
            models[spec.id] = chassis
    var selection = api.load_script("sandbox.gd")
    if selection and not models.is_empty():
        sandbox = selection.new()
        sandbox.setup(self,registry.definitions)

func register_vehicle(spec: Dictionary) -> bool:
    if not registry.register_vehicle(spec):
        return false
    if spec.has("icon"):
        var image = Image.load_from_file(api.mod_dir.path_join(spec.icon))
        if image and not image.is_empty():
            image.generate_mipmaps()
            icons[spec.id] = ImageTexture.create_from_image(image)
        else:
            api.log_error("Missing card image for " + spec.id)
    return true

func _remove_card(id):
    var card = buttons.get(id)
    buttons.erase(id)
    if is_instance_valid(card) and not card.is_queued_for_deletion():
        card.hide()
        card.queue_free()

func _clear_cards():
    for id in buttons.keys():
        _remove_card(id)

# A private instance of the game's card class. Keep it out of the native
# tool table, so clicks never buy the underlying Bradley.
func _refresh_cards(game):
    var bar = game.command.get("_rts_sidebar")
    var grid = bar.get("_grid") if is_instance_valid(bar) else null
    if not is_instance_valid(grid) or not bar.get("_cards") is Dictionary:
        _clear_cards()
        return
    var site = rules.factory(game,pending)
    var job = pending.get(site.get_instance_id()) if is_instance_valid(site) else null
    var offsets := {}
    for id in registry.definitions:
        var spec = registry.definitions[id]
        var anchor = bar._cards.get(spec.tool)
        if not is_instance_valid(anchor) or anchor.get_parent() != grid or not anchor.visible or not anchor.has_method("update_view"):
            _remove_card(id)
            continue
        var q = rules.quote(game,site,spec)
        if q.is_empty():
            _remove_card(id)
            continue
        var card = buttons.get(id)
        if not is_instance_valid(card) or card.is_queued_for_deletion() or card.get_parent() != grid:
            _remove_card(id)
            card = anchor.get_script().new()
            card.name = id
            card.size_flags_horizontal = anchor.size_flags_horizontal
            grid.add_child(card)
            card.initialise(anchor._look)
            card.pressed.connect(_order.bind(id))
            buttons[id] = card
        card.custom_minimum_size = anchor.custom_minimum_size
        offsets[anchor] = offsets.get(anchor,0)+1
        var index: int = anchor.get_index()+offsets[anchor]
        if card.get_index() != index:
            grid.move_child(card,index)
        var active: bool = job != null and job.id == id
        var reason: String = "" if active else ("FACTORY BUSY" if job else q.reason)
        var running: bool = active and site.supplied() and site.queue.is_empty()
        var queue := {"count":int(active),"front":active,"running":running,
            "progress":clampf(1.0-job.left/job.duration,0,1) if active else 0.0,
            "seconds":ceili(job.left) if active else 0,"rate":1.0 if running else 0.0}
        var price: int = job.price if active else q.price
        var item := {"tool":-1,"name":spec.get("card",spec.title.to_upper()),"cost":price,
            "was":price,"cat":bar._category,"ok":reason.is_empty(),"why":reason,
            "note":spec.get("note",""),"roll":"","current":false,"queue":queue,"keep":true}
        card.update_view(item,icons.get(id),queue,true)
        # Native manpower lookup only knows stock tools.
        if card.men != q.men:
            card.men = q.men
            card._face.queue_redraw()
        var hint = "Cancel order" if active else (reason if reason else "Start production. Charged on delivery.")
        card.tooltip_text = spec.title+"\n"+item.note+"\n"+hint
        if failed:
            card.tooltip_text += "\n"+failed

# Stock Bradley cards include the cannon, coax and troop bay for both variants.
# Keep the selected vehicle's live values but only show its actual weapon.
func _refresh_dossier(cmd):
    var panel = cmd.get("_dossier") if is_instance_valid(cmd) else null
    if not is_instance_valid(panel) or not panel.get("_hulls") is Array or panel._hulls.size()!=1:
        return
    var v = panel._hulls[0]
    if not is_instance_valid(v) or not v.has_meta(&"bw_unit_id"):
        return
    var id = v.get_meta(&"bw_unit_id")
    var card = panel.get("_hull_card")
    if not models.has(id) or v.dead or not v.hull_ammo or not is_instance_valid(card) or not card.is_visible_in_tree():
        return
    if not card.has_method("show_hull") or not card.get("vm") is Dictionary or card.vm.is_empty():
        return
    var spec = registry.definitions[id]
    var row = models[id].weapon_row(v)
    var arms = [row]
    if card.vm.get("name") == spec.title and card.vm.get("photo") == icons.get(id) and card.vm.get("arms") == arms:
        return
    var view = card.vm.duplicate()
    view.name = spec.title
    view.photo = icons.get(id)
    view.notes = spec.note
    view.arms = arms
    card.show_hull(view)

func _active():
    if not api or api.is_online_mp() or not api.is_in_match():
        return null
    var game = api.get_game()
    if not is_instance_valid(game) or game.match_over or not is_instance_valid(game.get("command")) or not is_instance_valid(game.get("supply")):
        return null
    return game

func _order(id: String):
    var game = _active()
    if not is_instance_valid(game) or game != battle:
        return
    var site = rules.factory(game,pending)
    if not is_instance_valid(site):
        return
    var key = site.get_instance_id()
    if pending.has(key):
        if pending[key].id != id: return
        pending.erase(key)
        cooldown = 0
        return
    var spec = registry.definitions[id]
    var quote = rules.quote(game,site,spec)
    if quote.is_empty() or quote.reason != "":
        return
    var duration := maxf(1.0,site.cycle_time())
    pending[key] = {"id":id,"site":site,"owner":game.command.force,"team":game.command.team,
        "price":quote.price,"duration":duration,"left":duration}
    failed = ""
    cooldown = 0

func _restore_wiesels(game):
    # Native loading restores a plain Bradley with the saved variant ID.
    # The chassis accepts only the stock script, so fitting happens once.
    for v in game.vehicles:
        if not is_instance_valid(v) or v.dead or not v.has_meta(&"bw_unit_id"):
            continue
        var id = v.get_meta(&"bw_unit_id")
        if models.has(id) and v.kind == registry.definitions[id].kind:
            models[id].fit(v, true)

func _process(delta):
    if sandbox and cooldown <= delta:
        sandbox.refresh()
        if is_instance_valid(sandbox.game) and not api.is_online_mp():
            if api.is_in_match():
                _restore_wiesels(sandbox.game)
            _refresh_dossier(sandbox.game.get("command"))
    cooldown -= delta
    if cooldown > 0 and pending.is_empty():
        return
    var game = _active()
    if not is_instance_valid(game) or game != battle:
        pending.clear()
        _clear_cards()
        if is_instance_valid(battle) and battle.child_entered_tree.is_connected(_projectile):
            battle.child_entered_tree.disconnect(_projectile)
        battle = game
        failed = ""
        if not is_instance_valid(game):
            cooldown = 0.25
            return
        game.child_entered_tree.connect(_projectile)
    for key in pending.keys():
        var job = pending[key]
        if not is_instance_valid(job.site) or job.site.hp <= 0 or job.site.team != job.team or game.command.force != job.owner or game.command.team != job.team:
            pending.erase(key)
            continue
        if get_tree().paused or not job.site.supplied() or not job.site.queue.is_empty():
            continue
        job.left -= delta
        if job.left > 0:
            continue
        pending.erase(key)
        var quote = rules.quote(game,job.site,registry.definitions[job.id])
        if quote.is_empty() or quote.reason != "" or quote.price != job.price:
            failed = "Order cancelled"
        elif not registry.purchase(job.id,game,job.site,job.team,job.owner,job.price,quote.men):
            failed = "Vehicle unavailable"
            api.log_error("Fahrzeug konnte nicht erzeugt werden: "+job.id)
        else:
            rules.invalidate(job.team)
    if cooldown > 0:
        return
    cooldown = 0.15
    _refresh_cards(game)

func _projectile(node):
    if node is Node3D and node.get("harm_k") is float and node.get("calibre") is float:
        _round.call_deferred(node)

func _round(shell):
    if not is_instance_valid(shell) or not shell.is_inside_tree() or shell.get("net_cosmetic"):
        return
    var shooter = shell.get("shooter")
    if is_instance_valid(shooter) and shooter.get_meta(&"bw_unit_id","") == "bw_wiesel_mk20":
        models["bw_wiesel_mk20"].balance.fit_round(shell)

func _mod_unload():
    if is_instance_valid(battle) and battle.child_entered_tree.is_connected(_projectile):
        battle.child_entered_tree.disconnect(_projectile)
    if sandbox:
        sandbox.close()
    for chassis in models.values():
        chassis.close()
    pending.clear()
    _clear_cards()
    set_process(false)

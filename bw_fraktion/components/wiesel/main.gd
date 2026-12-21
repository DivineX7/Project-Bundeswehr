extends Node

# Instance per match. Only the authority touches the economy and creates hulls.
var session
var api
var registry
var rules
var models := {}
var icons := {}
var buttons := {}
var cooldown := 0.0
var pending := {}
var failed := ""
var link
var plan := {}

func setup(owner):
    session=owner
    api=owner.service("wiesel")
    var catalog=api.load_script("registry.gd")
    var adapter=api.load_script("factory.gd")
    var model=api.load_script("chassis.gd")
    if not catalog or not adapter or not model:return false
    registry=catalog.new()
    rules=adapter.new()
    for variant in ["mk20","tow"]:
        var entry=api.load_script(variant+".gd")
        if not entry:return false
        var chassis=model.new()
        chassis.setup(api,owner.data,variant=="tow")
        var spec=entry.new().definition(chassis)
        models[spec.id]=chassis
        if not registry.register_vehicle(spec) or not chassis.prepare():return false
        icons[spec.id]=api.load_texture(spec.icon)
        if not icons[spec.id]:return false
    if owner.api.is_online_mp():
        var sync=api.load_script("sync.gd")
        if not sync:return false
        link=sync.new()
        if not link.setup(self):return false
    if not client():
        owner.game.child_entered_tree.connect(_projectile)
        if owner.sandbox_mode:
            var root=owner.get_parent()
            var counts=root.mp.sandbox_counts() if link else root.sandbox.counts
            for side in owner.sides:
                var row=counts.get(str(side),[0,0,0])
                if row[1]+row[2]>0:plan[side]=row.duplicate()
    return true

func client():
    return link!=null and link.net.is_client()

# Split the initial sandbox formation in native Bradley order. Native
# placement and limits still see exactly one combined hull count.
func classify(v):
    if v.has_meta(&"bw_unit_id"):return true
    if client():return link.classify(v)
    if not plan.has(v.team):return false
    var row=plan[v.team]
    for i in 3:
        if row[i]<=0:continue
        row[i]-=1
        if row[0]+row[1]+row[2]==0:plan.erase(v.team)
        if i==0:return false
        return registry.configure(registry.definitions.keys()[i-1],v)
    return false

func _visible_job(site):
    if not is_instance_valid(site):return null
    if client():return link.job_for(site)
    var job=pending.get(site.get_instance_id())
    if not job:return null
    var view=job.duplicate()
    view.mine=job.peer==0
    view.running=site.supplied() and site.queue.is_empty()
    return view

func _order(id):
    var game=session.game
    if not _can_order(game):return
    var site=rules.factory(game,pending)
    if not is_instance_valid(site):return
    var job=_visible_job(site)
    var cancel=job!=null
    if cancel and (not job.mine or job.id!=id):return
    if client():
        link.request(site,id,cancel)
    else:
        submit(site,id,game.command.team,game.command.force,0,cancel)

func _can_order(game):
    return not session.sandbox_mode and is_instance_valid(game) and game.cfg==session.cfg and not game.match_over and is_instance_valid(game.command) and not game.command.spectating and session.owns(game.command.team)

func submit(site,id,team,owner,peer,cancel):
    var game=session.game
    if client() or session.sandbox_mode or game.match_over or game.cfg!=session.cfg or not session.owns(team):return false
    if not registry.definitions.has(id) or not rules.eligible(site,team,owner) or not site in game.supply.facilities:return false
    var key=site.get_instance_id()
    if cancel:
        var job=pending.get(key)
        if not job or job.peer!=peer or job.id!=id or job.team!=team or job.owner!=owner:return false
        pending.erase(key)
    else:
        if pending.has(key):return false
        var q=rules.quote(game,site,registry.definitions[id],team,owner)
        if q.is_empty() or q.reason!="":return false
        var duration=maxf(1.0,site.cycle_time())
        pending[key]={"id":id,"site":site,"owner":owner,"team":team,"peer":peer,
            "price":q.price,"duration":duration,"left":duration}
    failed=""
    cooldown=0
    return true

func _advance(delta):
    var game=session.game
    for key in pending.keys():
        var job=pending[key]
        if not rules.eligible(job.site,job.team,job.owner) or (job.peer and not link.authorized(job.peer,job.team,job.owner)):
            pending.erase(key)
            continue
        if get_tree().paused or not job.site.supplied() or not job.site.queue.is_empty():continue
        job.left-=delta
        if job.left>0:continue
        pending.erase(key)
        var q=rules.quote(game,job.site,registry.definitions[job.id],job.team,job.owner)
        if q.is_empty() or q.reason!="" or q.price!=job.price:continue
        if registry.purchase(job.id,game,job.site,job.team,job.owner,job.price,q.men):
            rules.invalidate(job.team)
        else:
            api.log_error("Wiesel purchase failed: "+job.id)

func tick(delta):
    var game=session.game
    if not client() and not pending.is_empty() and not game.match_over:_advance(delta)
    if link:link.tick()
    # Defilade can rebuild the selected Bradley card on any frame. Correct
    # its weapon rows before layout is drawn, even while the shop is idle.
    _refresh_dossier(game.get("command"))
    cooldown-=delta
    if cooldown>0:return
    cooldown=0.15
    if _can_order(game):_refresh_cards(game)
    elif not buttons.is_empty():_clear_cards()

func close():
    if link:link.close()
    link=null
    if is_instance_valid(session.game) and session.game.child_entered_tree.is_connected(_projectile):
        session.game.child_entered_tree.disconnect(_projectile)
    for chassis in models.values():chassis.close()
    models.clear()
    pending.clear()
    _clear_cards()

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
    var job = _visible_job(site)
    var offsets := {}
    for id in registry.definitions:
        var spec = registry.definitions[id]
        var anchor = bar._cards.get(spec.tool)
        if not is_instance_valid(anchor) or anchor.get_parent() != grid or not anchor.visible or not anchor.has_method("update_view"):
            _remove_card(id)
            continue
        var q = rules.quote(game,site,spec,game.command.team,game.command.force)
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
        var active: bool = job != null and job.id == id and job.mine
        var reason: String = "" if active else ("FACTORY BUSY" if job else q.reason)
        var running: bool = active and job.running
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

func _weapon_row(v, missile: bool):
    var ammo = v.hull_ammo
    if missile:
        # Native store rows keep one slot per missile, including empty slots.
        return {"word":"TOW", "arm":2, "n":ammo.tows, "max":ammo.tows_max, "look":0, "fill":0.0}
    var capacity = ammo.belt_size(v.kind)
    return {"word":"20 mm  %d + %d" % [v._mg_belt,ammo.stow], "arm":1,
        "frac":clampf(float(v._mg_belt)/maxi(1,capacity),0,1), "changing":v._mg_reload>0}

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
    var arms = [_weapon_row(v, models[id].missile)]
    if card.vm.get("name") == spec.title and card.vm.get("photo") == icons.get(id) and card.vm.get("arms") == arms:
        return
    var view = card.vm.duplicate()
    view.name = spec.title
    view.photo = icons.get(id)
    view.notes = spec.note
    view.arms = arms
    card.show_hull(view)

func _projectile(node):
    if node is Node3D and node.get("harm_k") is float and node.get("calibre") is float:
        _round.call_deferred(node)

func _round(shell):
    if not is_instance_valid(shell) or not shell.is_inside_tree() or shell.get("net_cosmetic"):
        return
    var shooter = shell.get("shooter")
    if not client() and models.has("bw_wiesel_mk20") and is_instance_valid(shooter) and not shooter.get("net_puppet") and shooter.get_meta(&"bw_unit_id","") == "bw_wiesel_mk20":
        models["bw_wiesel_mk20"].balance.fit_round(shell)

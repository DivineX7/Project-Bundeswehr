extends Node

# Instance per match. Only the authority touches the economy and creates hulls.
var session
var api
var registry
var rules
var models := {}
var icons := {}
var marks := {}
var tow_countdowns := {}
var buttons := {}
var cooldown := 0.0
var link
var plan := {}
var puma

func setup(owner, display_only=false):
    session=owner
    api=owner.service("wiesel")
    var catalog=api.load_script("registry.gd")
    var adapter=api.load_script("factory.gd")
    var model=api.load_script("chassis.gd")
    if not catalog or not adapter or not model:return false
    registry=catalog.new()
    for variant in ["mk20","tow","puma"]:
        var entry=api.load_script(variant+".gd")
        if not entry:return false
        var assets=api
        var chassis
        if variant=="puma":
            assets=owner.service("puma")
            var script=assets.load_script("main.gd")
            if not script:return false
            puma=script.new()
            puma.setup(assets,self)
            chassis=puma
        else:
            chassis=model.new()
            chassis.setup(api,owner.data,variant=="tow")
        var spec=entry.new().definition(chassis)
        models[spec.id]=chassis
        if not registry.register_vehicle(spec) or (not display_only and not chassis.prepare()):return false
        icons[spec.id]=assets.load_texture(spec.icon)
        marks[spec.id]=assets.load_texture(spec.icon.get_basename()+"-Mark.png")
        if not icons[spec.id] or not marks[spec.id]:return false
    if display_only:return true
    rules=adapter.new()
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
                var row=counts.get(str(side),[])
                if row.size()>1 and row.slice(1).any(func(n):return n>0):
                    plan[side]=row.duplicate()
    return true

func client():
    return link!=null and link.net.is_client()

# Split the initial sandbox formation in native Bradley order. Native
# placement and limits still see exactly one combined hull count.
func classify(v):
    if v.has_meta(&"bw_unit_id"):return true
    if client():return link.classify(v)
    if v.has_meta(&"bw_carrier"):
        var selected=v.get_meta(&"bw_carrier")
        return selected!="" and registry.configure(selected,v)
    if not plan.has(v.team):return false
    var row=plan[v.team]
    for i in row.size():
        if row[i]<=0:continue
        row[i]-=1
        if not row.any(func(n):return n>0):plan.erase(v.team)
        if i==0:return false
        return registry.configure(registry.definitions.keys()[i-1],v)
    return false

func _order(id,cancel=false):
    var game=session.game
    if not _can_order(game):return
    var site=rules.cancel_site(game,id) if cancel else rules.factory(game)
    if not is_instance_valid(site):return
    if client():
        link.request(site,id,cancel)
    else:
        submit(site,id,game.command.team,game.command.force,cancel)

func _can_order(game):
    return not session.sandbox_mode and is_instance_valid(game) and game.cfg==session.cfg and not game.match_over and is_instance_valid(game.command) and not game.command.spectating and session.owns(game.command.team)

func submit(site,id,team,owner,cancel):
    var game=session.game
    if client() or session.sandbox_mode or game.match_over or game.cfg!=session.cfg or not session.owns(team):return false
    if not registry.definitions.has(id) or not rules.eligible(site,team,owner) or not site in game.supply.facilities:return false
    cooldown=0
    if cancel:return rules.cancel(game.supply,site,id,owner)
    var q=rules.quote(game,site,registry.definitions[id],team,owner)
    if q.is_empty() or q.reason!="":return false
    return rules.enqueue(game.supply,site,id,owner,q)

func produce(site,unit):
    var id=rules.ORDERS.find_key(unit)
    if id==null:return false
    if client():return true
    if not registry.deliver(id,session.game,site):
        rules.refund(session.game.supply,site.team,site.last_force,site.last_paid)
        api.log_error("Vehicle delivery failed: "+id)
    rules.invalidate(site.team)
    cooldown=0
    return true

func tick(delta):
    var game=session.game
    if link:link.tick()
    if puma:puma.tick(delta)
    # Defilade can rebuild the selected Bradley card on any frame. Correct
    # its weapon rows before layout is drawn, even while the shop is idle.
    _refresh_dossier(game.get("command"))
    cooldown-=delta
    if cooldown>0:return
    cooldown=0.15
    if _can_order(game):_refresh_cards(game)
    elif not buttons.is_empty():_clear_cards()

func close():
    var game=session.game
    if rules and not client() and not session.sandbox_mode and is_instance_valid(game) and game.cfg==session.cfg and is_instance_valid(game.supply):
        rules.release(game.supply,session.sides)
    if link:link.close()
    link=null
    if is_instance_valid(session.game) and session.game.child_entered_tree.is_connected(_projectile):
        session.game.child_entered_tree.disconnect(_projectile)
    for chassis in models.values():chassis.close()
    models.clear()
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
    var site = rules.factory(game)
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
            card.cancel_pressed.connect(_order.bind(id,true))
            buttons[id] = card
        card.custom_minimum_size = anchor.custom_minimum_size
        offsets[anchor] = offsets.get(anchor,0)+1
        var index: int = anchor.get_index()+offsets[anchor]
        if card.get_index() != index:
            grid.move_child(card,index)
        var queue = rules.state(game,id)
        var reason = q.reason
        var price: int = q.price
        var item := {"tool":-1,"name":spec.get("card",spec.title.to_upper()),"cost":price,
            "was":price,"cat":bar._category,"ok":reason.is_empty(),"why":reason,
            "note":spec.get("note",""),"roll":"","current":false,"queue":queue,"keep":true}
        card.update_view(item,icons.get(id),queue,true)
        # Native manpower lookup only knows stock tools.
        if card.men != q.men:
            card.men = q.men
            card._face.queue_redraw()
        card.tooltip_text = spec.title+" · "+item.note
        if reason:card.tooltip_text+="\n"+reason

# Some game versions emit no wait message while a TOW is reloading.
# Track only our own added labels so other order feedback takes precedence.
func fill_tow_countdowns(labels: Dictionary, cmd):
    var active := {}
    if is_instance_valid(cmd) and not cmd.spectating:
        for v in cmd.selected_vehicles:
            if not is_instance_valid(v) or v.dead or v.team != cmd.team or v.force != cmd.force:continue
            if v.get_meta(&"bw_unit_id","") != "bw_wiesel_tow" or not v.hull_ammo:continue
            var id = v.get_instance_id()
            var label = labels.get(id)
            if label != null and (not is_same(label,tow_countdowns.get(id)) or not label[1].begins_with("RELOADING ")):continue
            var seconds = v.tow_reload_seconds()
            if seconds <= 0 or v.hull_ammo.tows <= 0:continue
            if label == null:label = [weakref(v),"",0.0]
            label[1] = "RELOADING %d s" % seconds
            label[2] = 0.0
            labels[id] = label
            active[id] = label
    for id in tow_countdowns:
        if not active.has(id) and is_same(labels.get(id),tow_countdowns[id]) and labels[id][1].begins_with("RELOADING "):
            labels.erase(id)
    tow_countdowns = active

# Older versions may report empty cannon ammunition on a missile-only Bradley.
func refresh_tow_marks(marks: Dictionary, cmd=null):
    fill_tow_countdowns(marks,cmd)
    for id in marks.keys():
        if tow_countdowns.has(id):continue
        var mark = marks[id]
        if not mark is Array or mark.size() < 3 or not mark[0] is WeakRef:
            continue
        if mark[1] != "OUT OF AMMO" and not mark[1].begins_with("RELOADING "):
            continue
        var v = mark[0].get_ref()
        if not is_instance_valid(v) or v.get_meta(&"bw_unit_id","") != "bw_wiesel_tow" or not v.hull_ammo:
            continue
        var seconds = v.tow_reload_seconds()
        if v.hull_ammo.tows <= 0:
            mark[1] = "OUT OF AMMO"
        elif seconds > 0:
            mark[1] = "RELOADING %d s" % seconds
            # UnitWord restarts its grace period each time it restores the
            # stock warning. The countdown needs to be visible immediately.
            mark[2] = 0.0
        else:
            marks.erase(id)

func _weapon_row(v, missile: bool):
    var ammo = v.hull_ammo
    if missile:
        # Native store rows keep one slot per missile, including empty slots.
        var seconds = v.tow_reload_seconds()
        var word = "TOW  %d s" % seconds if seconds > 0 else "TOW"
        return {"word":word, "arm":2, "n":ammo.tows, "max":ammo.tows_max, "look":0, "fill":0.0}
    var capacity = ammo.belt_size(v.kind)
    var remote = link.mk20_readout(v) if client() else null
    var belt = remote.belt if remote else v._mg_belt
    var reserve = remote.reserve if remote else mini(ammo.stow,ammo.stow_max)
    var changing = remote.changing if remote else v._mg_reload>0
    return {"word":"20 mm  %d + %d" % [belt,reserve], "arm":1,
        "frac":clampf(float(belt)/maxi(1,capacity),0,1), "changing":changing}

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
    if not models.has(id) or v.dead or not is_instance_valid(card):
        return
    if not card.has_method("show_hull") or not card.get("vm") is Dictionary or card.vm.is_empty():
        return
    if card.vm.has("id") and card.vm.id != v.get_instance_id():
        return
    var spec = registry.definitions[id]
    if id=="bw_puma_s1":
        puma.dossier(v,card,spec,icons.get(id))
        return
    # A replica can be identified before its ammunition snapshot is available.
    var arms = [_weapon_row(v, models[id].missile)] if v.hull_ammo else []
    if card.vm.get("name") == spec.title and card.vm.get("photo") == icons.get(id) and card.vm.get("arms") == arms and card.vm.get("notes") == spec.note:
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

extends RefCounted

# The native roster has fixed hull indices. Keep one combined slot for
# limits, totals and formation placement. Only the individual tiles split the count.
class Counts extends AutoBattle:
    var roster
    var extras := {}

    func count(side: int, card: Dictionary) -> int:
        var total = roster.count(side,card)
        var taken = 0
        for n in extras.values():
            taken += n
        if taken > total:
            extras.clear()
            taken = 0
        return extras.get(card.bw_id,0) if card.has("bw_id") else total-taken

class Pair extends AutoBattlerPage:
    var picker
    var anchor
    var tiles := {}

    func step_card(u: Control, n: int) -> void:
        var amount = maxi(n,-battle.count(u.side,u.card))
        if not amount:
            return
        var change = picker.battle.step(u.side,u.card,amount)
        if u.card.has("bw_id"):
            var id = u.card.bw_id
            battle.extras[id] = battle.extras.get(id,0) + change
        u.pulse = 1.0
        picker._refresh()
        for tile in tiles.values():
            tile.queue_redraw()
        anchor.queue_redraw()

    func release():
        if is_instance_valid(anchor) and anchor.page == self:
            anchor.page = picker
            anchor.queue_redraw()
        for tile in tiles.values():
            if is_instance_valid(tile):
                tile.hide()
                tile.queue_free()
        queue_free()

var picker
var pairs := {}
var plan := {}
var game
var units
var specs
var anchor_spec
var config
var previous := {}

func setup(owner, definition):
    units = owner
    specs = definition
    anchor_spec = specs.values()[0]
    game = owner.api.get_game()

func _clear():
    for pair in pairs.values():
        pair.release()
    pairs.clear()
    if is_instance_valid(picker) and picker.start_pressed.is_connected(_start):
        picker.start_pressed.disconnect(_start)
    picker = null

func close():
    _clear()
    if is_instance_valid(game) and game.child_entered_tree.is_connected(_spawn):
        game.child_entered_tree.disconnect(_spawn)

func refresh():
    if not is_instance_valid(game):
        game = units.api.get_game()
    if not is_instance_valid(game) or units.api.is_online_mp():
        close()
        plan.clear()
        return
    var menu = game.get("tester_menu")
    if not is_instance_valid(menu) or not menu.visible:
        if picker != null or not pairs.is_empty():
            _clear()
        return
    if config != null and game.cfg != config:
        close()
        config = null
        plan.clear()
    if not is_instance_valid(picker):
        _clear()
        picker = menu.find_child("AutoBattler",true,false)
    if not is_instance_valid(picker) or not picker.is_visible_in_tree() or picker.lobby_mode or picker._net_role or not picker.battle:
        _clear()
        return
    if not picker.start_pressed.is_connected(_start):
        picker.start_pressed.connect(_start)
    var opening = pairs.is_empty() and not previous.is_empty()
    var restore = opening and previous.armies == picker.battle.to_dict().armies
    for side in picker._cards.size():
        var row = picker._cards[side]
        var anchor
        if picker.battle.factions[side] == Faction.Kind.BLUE:
            for c in row:
                if c.card.get("vehicle",false) and c.card.get("tool") == anchor_spec.tool:
                    anchor = c
                    break
        var pair = pairs.get(side)
        if pair and (not is_instance_valid(pair.anchor) or pair.anchor != anchor or pair.battle.roster != picker.battle):
            pair.release()
            pairs.erase(side)
            pair = null
        if not anchor:
            continue
        if not pair:
            pair = Pair.new()
            pair.picker = picker
            pair.battle = Counts.new()
            pair.battle.roster = picker.battle
            if restore:
                pair.battle.extras = previous.get(side,{}).duplicate()
            pair.anchor = anchor
            anchor.queue_redraw()
            anchor.page = pair
            for spec in specs.values():
                var tile = anchor.get_script().new()
                pair.tiles[spec.id] = tile
                tile.name = spec.id + "_" + str(side)
                tile.page = pair
                tile.side = side
                tile.card = anchor.card.duplicate()
                tile.card.name = spec.card
                tile.card.bw_id = spec.id
                tile.tex = units.icons.get(spec.id)
                tile.tooltip_text = spec.title + "\n" + spec.note
                picker.add_child(tile)
            pairs[side] = pair
        var last = row.back()
        var offset = last.position-row[-2].position
        var position = last.position
        pair.battle.count(side,anchor.card)
        for tile in pair.tiles.values():
            position += offset
            tile.size = last.size
            tile.position = position
            tile.queue_redraw()
    if opening:
        previous.clear()

func _start(_spectate):
    plan.clear()
    config = null
    previous = {"armies":picker.battle.to_dict().armies.duplicate(true)}
    for side in pairs:
        var pair = pairs[side]
        if not is_instance_valid(pair.anchor) or not pair.anchor in picker._cards[side]:
            continue
        var skip = pair.battle.count(side,pair.anchor.card)
        var queue := []
        for id in pair.tiles:
            for i in pair.battle.extras.get(id,0):
                queue.append(id)
        if not queue.is_empty():
            previous[side] = pair.battle.extras.duplicate()
            plan[side] = {"skip":skip,"queue":queue}
    if not plan.is_empty() and not game.child_entered_tree.is_connected(_spawn):
        game.child_entered_tree.connect(_spawn)

func _spawn(node):
    if not is_instance_valid(game.cfg) or game.cfg.mode != MatchConfig.Mode.SANDBOX or units.api.is_online_mp():
        return
    if config == null:
        config = game.cfg
    if game.cfg != config:
        return
    if node is Vehicle and not plan.is_empty() and not node.has_meta(&"bw_unit_id"):
        # Kind and team are assigned after add_child. Block the Marder scan
        # until setup finishes, even if it runs earlier in this same frame.
        node.set_meta(&"bw_unit_id","pending_sandbox")
        _fit.call_deferred(node)
    elif not is_instance_valid(game.supply):
        units._projectile(node)

func _fit(v):
    if not is_instance_valid(v) or v.get_meta(&"bw_unit_id","") != "pending_sandbox":
        return
    v.remove_meta(&"bw_unit_id")
    if v.kind != anchor_spec.kind or not plan.has(v.team) or game.cfg != config:
        return
    var entry = plan[v.team]
    if entry.skip > 0:
        entry.skip -= 1
        return
    var id = entry.queue.pop_front()
    if entry.queue.is_empty():
        plan.erase(v.team)
    if not units.registry.configure(id,v):
        units.api.log_error("Sandbox vehicle unavailable: " + id)

extends SceneTree

class Hull extends Node:
    var kind := 9
    var force := -1
    var men_paid := -1
    var fitted := false

class Factory extends RefCounted:
    var hp := 100
    var team := 0
    var queue := []
    func supplied(): return true
    func cycle_time(): return 5.0
    var rally := Vector3.ZERO
    func spawn_point(): return Vector3.ONE

class Card extends Button:
    var _look = null
    var _face = self
    var cost := 0
    var men := 0
    var queued := 0
    func initialise(_style): pass
    func update_view(item,_icon,queue,_unit):
        cost = item.cost
        disabled = not item.ok
        queued = queue.count

class World extends Node:
    var _rts_sidebar = self
    var _grid = GridContainer.new()
    var _category := 3
    var _cards = {4:Card.new()}
    func factory(_game,_pending): return selected_facility
    var match_over := false
    var online := false
    var command = self
    var selected_facility = Factory.new()
    var team := 0
    var force := 3
    func is_in_match(): return true
    func get_game(): return self
    func is_online_mp(): return online
    func quote(_game,_site,_spec): return {"price":40,"men":2,"reason":""}
    func invalidate(_team): pass
    var supply = self
    var vehicles := []
    var cash := 100
    var men := 2
    var men_bought := {0:0}
    var mode := "ok"
    var rallied = null
    func spend(team,cost,owner):
        assert(team == 0 and owner == 3)
        if cash < cost: return false
        cash -= cost
        return true
    func spend_men(team,n,_owner):
        if men < n: return false
        men -= n
        men_bought[team] += n
        return true
    func credit(_team,cost,_owner): cash += cost
    func credit_men(_team,n,_owner): men += n
    func spawn_rts_vehicle(_team,pos,kind,_site):
        assert(kind == 9 and pos == Vector3.ONE)
        if mode == "null": return null
        var hull = Hull.new()
        add_child(hull)
        if mode == "wrong": hull.kind = 8
        vehicles.append(hull)
        return hull
    func send_to_rally(hull,_site,_kind): rallied = hull
    func fit(hull):
        assert(hull.get_meta("bw_unit_id") == "bw_wiesel_mk20")
        if mode == "fail": return false
        hull.fitted = true
        return true

func _initialize():
    run.call_deferred()

func run():
    quit(1)
    var reg = load("res://../units/registry.gd").new()
    var world = World.new()
    root.add_child(world)
    var site = Factory.new()
    var id := "bw_wiesel_mk20"
    var entry = {"id":id,"kind":9,"tool":4,"title":"Wiesel","price_factor":0.4,"crew":2,"fit":world.fit}
    assert(not reg.register_vehicle({}))
    assert(reg.register_vehicle(entry))
    assert(not reg.register_vehicle(entry))
    var original = world.spawn_rts_vehicle(0,Vector3.ONE,9,site)
    assert(not reg.purchase("unknown",world,site,0,3,40,2))
    assert(not reg.purchase(id,world,site,0,3,101,2))
    world.men = 1
    assert(not reg.purchase(id,world,site,0,3,40,2))
    world.men = 2
    for mode in ["null","wrong","fail"]:
        world.mode = mode
        assert(not reg.purchase(id,world,site,0,3,40,2))
        assert(world.cash == 100 and world.men == 2 and world.men_bought[0] == 0)
        assert(world.vehicles == [original])
    world.mode = "ok"
    assert(reg.purchase(id,world,site,0,3,40,2))
    var w = world.vehicles[1]
    assert(w.fitted and w.force == 3 and w.men_paid == 2 and world.rallied == w)
    assert(not reg.configure(id,w))
    assert(world.cash == 60 and world.men == 0 and world.men_bought[0] == 2)
    assert(not original.fitted and not original.has_meta("bw_unit_id"))
    assert(reg.purchase(id,world,site,0,3,40,0))
    assert(world.cash == 20 and world.vehicles.size() == 3)
    var shop = load("res://../units/main.gd").new()
    shop.api = world
    shop.registry = load("res://../units/registry.gd").new()
    shop.rules = world
    world.cash = 100
    world.men = 2
    root.add_child(shop)
    world.add_child(world._grid)
    world._grid.add_child(world._cards[4])
    world._grid.add_child(Button.new())
    assert(shop.register_vehicle(entry))
    shop._process(0.2)
    assert(shop.buttons[id].cost == 40 and shop.buttons[id].men == 2)
    assert(world._grid.get_child(1)==shop.buttons[id])
    shop._process(0.3)
    assert(world._grid.get_child_count()==3)
    shop.buttons[id].pressed.emit()
    shop._process(2)
    assert(world.cash == 100 and shop.pending.size() == 1)
    assert(shop.buttons[id].queued == 1)
    world._grid.get_child(1).free()
    shop._process(0.3)
    assert(shop.buttons[id].queued == 1 and world._grid.get_child_count()==3)
    shop.buttons[id].pressed.emit()
    assert(shop.pending.is_empty() and world.cash == 100)
    shop._order(id)
    world.selected_facility.queue.append(9)
    shop._process(10)
    assert(world.cash == 100)
    world.selected_facility.queue.clear()
    shop._process(6)
    assert(world.cash == 60 and world.men == 0 and shop.pending.is_empty())
    shop._order(id)
    world.online = true
    shop._process(1)
    assert(shop.buttons.is_empty() and shop.pending.is_empty())
    shop._mod_unload()
    shop.free()
    print("REGISTRY_OK")
    quit(0)

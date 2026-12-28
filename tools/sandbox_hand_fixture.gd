extends RefCounted

# Simulate one native Bradley column. Exercise the mod's actual Hand methods
# without loading the game, its models or its network layer.
const STUBS = """
class Vehicle:
    enum Kind { BRADLEY }
    var kind = Kind.BRADLEY
class CommandLayer:
    enum Tool { BRADLEY }
class Army:
    static func hull_index(_kind): return 0
class SandboxHand:
    var sb = {"units":[[],[]], "game":{"cfg":{"sandbox_armies":[{"hulls":[5]},{"hulls":[2]}]}}}
    var left = [{"hulls":[5]},{"hulls":[2]}]
    var limit = 25
    func left_of(t, _card): return left[t].hulls[0]
    func _take(t, card, n): left[t].hulls[0] = left_of(t,card)-n
    func _grow(t, card, n):
        sb.game.cfg.sandbox_armies[t].hulls[0] += n
        left[t].hulls[0] = left_of(t,card)+n
    func drop(t, card, _at, n):
        n = mini(n,limit)
        var extra = n-left[t].hulls[0]
        if extra>0: _grow(t,card,extra)
        _take(t,card,n)
        var result = []
        for i in n: result.append(Vehicle.new())
        sb.units[t].append_array(result)
        return result
"""

func verify():
    var source = FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../project_bundeswehr/fleet.gd"))
    var start = source.find("class Hand extends SandboxHand:")
    var script = GDScript.new()
    script.source_code = STUBS + source.substr(start,source.find("    func scatter(",start)-start)
    start = source.find("    func left_of(")
    script.source_code += source.substr(start,source.find("    func preset(",start)-start)
    assert(script.reload()==OK)
    var hand = script.Hand.new()
    hand.bw_sides = [0,1]
    var marder = {"tool":0}
    var puma = {"tool":0,"bw_id":"bw_puma_s1"}
    hand.carriers[0] = {"":2,"bw_puma_s1":3}
    for size in [1,5,25]:
        var batch = hand.drop(0,marder,Vector3.ZERO,size)
        assert(batch.size()==size and batch.all(func(v):return v.get_meta("bw_carrier")==""))
        assert(hand.left_of(0,puma)==3 and hand.left[0].hulls[0]==3+hand.left_of(0,marder))
    assert(hand.sb.game.cfg.sandbox_armies[0].hulls[0]==34)
    # Start with only Marders. A rejected or partial drop must never reserve
    # more vehicles than the game created or charge another card.
    hand.limit = 0
    assert(hand.drop(1,puma,Vector3.ZERO,5).is_empty() and not hand.carriers.has(1))
    hand.limit = 1
    var extra = hand.drop(1,puma,Vector3.ZERO,5)
    assert(extra.size()==1 and extra[0].get_meta("bw_carrier")==puma.bw_id)
    assert(hand.left_of(1,puma)==0 and hand.left_of(1,marder)==2)
    hand.sb.units[1].erase(extra[0])
    hand.left[1].hulls[0]+=1
    assert(hand.left_of(1,puma)==1 and hand.left_of(1,marder)==2)
    return true

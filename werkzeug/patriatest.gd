extends SceneTree
var mod_dir
var online = false
var vehicles = []
class Match extends Node:
    var command = self
    var _unit_marks = self
    var _baked_for = 1.5
var game = Match.new()
class Game:
    const Sfx = {"HULL_HMG": 83}
class Soldier:
    const MUZZLE_RANGE = 70.0
class Stock extends Node3D:
    var calls = []
    func _shoot_mg_at(origin: Vector3, at: Vector3, smoke_every: int, reach: float = Soldier.MUZZLE_RANGE, sound: int = -1, sound_db: float = 0.0) -> bool:
        calls.append([origin,at,smoke_every,reach,sound,sound_db])
        return true
class Gun extends RefCounted:
    var spec = {"gap":[0.55,1.15],"burst":[4,9],"interval":0.109,"reload":8.2,"belt":200}
class Tank extends Stock:
    var _mg_iv := 0.12
    var _mg_gap_t: Array[float] = [0.55,1.15]
    var apc_gun = Gun.new()
    const Kind = {"STRYKER": 19}
    func ctd_is_stunned(): return false
    func _shoot_mg_at(origin: Vector3, at: Vector3, smoke_every: int, reach: float = Soldier.MUZZLE_RANGE, sound: int = -1, sound_db: float = 0.0) -> bool:
        if has_meta("ctd_weapon_off") or has_meta("ctd_abandoned") or ctd_is_stunned():
            return false
        if kind == Kind.STRYKER and has_meta(&"_bw_patria_hmg"):
            var patria_audio: Callable = get_meta(&"_bw_patria_hmg")
            if patria_audio.is_valid() and patria_audio.call(sound_db):
                sound_db = -80.0
            sound = Game.Sfx.HULL_HMG
        return super._shoot_mg_at(origin, at, smoke_every, reach, sound, sound_db)

    var kind = 19
    var team = 0
    var dead = false
    var _mg
    var _mg_barrel
    var _mg_muzzle
    var bay = self
    var dismounting = false
    func aboard(): return 3
class Card extends Control:
    var label = "M1130"
    var texture
    var tool = 88
class Pic extends Control:
    var tex
class Tile extends Control:
    var card = {"tool":88,"name":"M1130","vehicle":true}
    var _pic
    var tex
func log_info(t): print(t)
func log_warn(t): push_error(t)
func load_gltf(f):
    var doc=GLTFDocument.new()
    var state=GLTFState.new()
    assert(doc.append_from_file(mod_dir.path_join(f),state)==OK)
    return doc.generate_scene(state)
func load_script(f):
    if f=="sound.gd": return null
    var s=GDScript.new()
    s.source_code=FileAccess.get_file_as_string(mod_dir.path_join(f)).replace("MenuMusic.sfx_bus()", "str(123)").replace("CommandLayer.Tool.STRYKER","88").replace("Vehicle.Kind.STRYKER","19").replace("Game.faction_of(v.team)","v.team").replace("Faction.Kind.BLUE","0")
    if f=="game.gd":
        s.source_code += """
class UnitFigures:
    static var _tex = {"0|stryker|19":ImageTexture.new(),"1|stryker|19":ImageTexture.new()}
    static func texture(team,figure,kind):
        return _tex["%d|%s|%d" % [team,figure,kind]]
"""
    assert(s.reload()==OK)
    return s
func is_online_mp(): return online
func is_in_match(): return true
func get_game(): return game
func get_vehicles(): return vehicles
func _initialize():
    run.call_deferred()
func check_faction_models():
    mod_dir = ProjectSettings.globalize_path("res://../bw_fraktion/components/patria").simplify_path()
    var faction = load(mod_dir.path_join("main.gd")).new()
    faction.api = self
    assert(faction.load_models() and faction.models.size() == 3)
    var paint = faction.models[0].mesh.surface_get_material(0)
    assert(paint and paint.albedo_texture)
    var wheels = load(mod_dir.path_join("wheels.gd"))
    for hull in faction.models:
        for path in [".","Ramp","Turret","Turret/Gun","WheelR1"]:
            assert(hull.get_node(path).mesh.surface_get_material(0) == paint)
        var batch = wheels.batch(hull)
        assert(batch.multimesh.instance_count == 6 and batch.multimesh.mesh.surface_get_material(0) == paint)
        hull.free()
    faction.free()

func run():
    check_faction_models()
    mod_dir=ProjectSettings.globalize_path("res://").path_join("../patria").simplify_path()
    var mod=load_script("main.gd").new()
    root.add_child(game)
    root.add_child(mod)
    mod._mod_init(self)
    assert(mod.models.size()==3)
    var blue=mod.bridge.stryker_mark()
    var red=mod.bridge.figures()["1|stryker|19"]
    var cam=Camera3D.new()
    game.add_child(cam)
    cam.make_current()
    var v=Tank.new()
    game.add_child(v)
    var stock=MeshInstance3D.new()
    stock.name="Model"
    stock.mesh=BoxMesh.new()
    v.add_child(stock)
    v._mg=Node3D.new()
    stock.add_child(v._mg)
    v._mg_barrel=Node3D.new()
    v._mg.add_child(v._mg_barrel)
    v._mg_muzzle=Node3D.new()
    v._mg_barrel.add_child(v._mg_muzzle)
    var other=Tank.new()
    other.kind=7
    game.add_child(other)
    assert(not mod._eligible(other))
    other.kind=19
    other.team=1
    assert(not mod._eligible(other))
    var preset = v.apc_gun.spec
    other.apc_gun.spec = preset
    var gap = v._mg_gap_t
    vehicles=[v,other]
    mod._process(.21)
    assert(mod.rigs.size()==1 and stock.layers==0)
    assert(mod.bridge.stryker_mark()==mod.side_mark and mod.side_mark!=null)
    assert(mod.bridge.figures()["1|stryker|19"]==red and game._baked_for==0.0)
    game._baked_for=1.5
    mod._process(.21)
    assert(game._baked_for==1.5)
    var r=mod.rigs[v.get_instance_id()]
    assert(is_equal_approx(60.0/v._mg_iv,600.0) and v._mg_gap_t==[0.45,0.95])
    assert(v.apc_gun.spec.interval==0.1 and v.apc_gun.spec.gap==v._mg_gap_t)
    assert(v.apc_gun.spec.reload==8.2 and v.apc_gun.spec.belt==200 and v.apc_gun.spec.burst==[4,9])
    assert(other.apc_gun.spec.interval==0.109 and other._mg_iv==0.12 and other.apc_gun.spec.gap==[0.55,1.15])
    v._mg_iv=0.12
    mod._process(.21)
    assert(v._mg_iv==0.1)
    assert(v._shoot_mg_at(Vector3.ZERO,Vector3.UP,3,78.0,12,-2.0))
    assert(v.calls[0][4]==83 and v.calls[0][5]==-2.0)
    v.calls.clear()
    mod.shots.append(AudioStreamWAV.new())
    for tank in [v,other]:
        tank.set_meta("ctd_weapon_off",true)
        assert(not tank._shoot_mg_at(Vector3.ZERO,Vector3.UP,3))
        tank.remove_meta("ctd_weapon_off")
        assert(tank._shoot_mg_at(Vector3.ZERO,Vector3.UP,3,78.0,12,-2.0))
        assert(tank.calls==[[Vector3.ZERO,Vector3.UP,3,78.0,83 if tank==v else 12,-80.0 if tank==v else -2.0]])
    v.position.z=-1
    v._mg.rotation.y=.6
    v._mg_barrel.rotation.x=.25
    v.dismounting=true
    for i in 3:
        cam.position.z=[10,47,105][i]
        mod._process(.21)
        assert(r.lod==i and r.art.mesh==mod.models[i].mesh)
        assert(r.wheels.multimesh.instance_count==6)
        assert(r.muzzle.global_position.is_equal_approx(r.tip.global_position))
    assert(r.ramp.rotation.x>0 and r.roll!=0 and is_equal_approx(r.turret.rotation.y,.6) and is_equal_approx(r.gun.rotation.x,.25))
    var card=Card.new()
    game.add_child(card)
    mod._patch([card],{})
    assert(card.texture and card.label==mod.TITLE.to_upper())
    var tile=Tile.new()
    tile._pic=Pic.new()
    tile.add_child(tile._pic)
    game.add_child(tile)
    mod._patch([tile],{})
    assert(tile._pic.tex==mod.icon and tile.card.name==mod.TITLE.to_upper())
    online=true
    mod._process(.21)
    assert(mod.bridge.stryker_mark()==blue and game._baked_for==0.0)
    assert(mod.rigs.is_empty() and stock.layers==1 and v._mg_muzzle.position==Vector3.ZERO and card.label=="M1130")
    assert(r.sequence==1 and not v.has_meta("_bw_patria_hmg") and not v.has_meta("_bw_patria_hmg_fired"))
    assert(v._shoot_mg_at(Vector3.ZERO,Vector3.UP,3) and v.calls[-1][4]==-1)
    assert(tile.card.name=="M1130" and not tile._pic.tex)
    online=false
    stock.name="StrykerBody"
    mod._process(.21)
    assert(mod.rigs.size()==1)
    mod._mod_unload()
    assert(stock.layers==1 and mod.bridge.stryker_mark()==blue)
    assert(v._mg_iv==0.12 and is_same(gap,v._mg_gap_t) and is_same(preset,v.apc_gun.spec))
    game.free()
    mod.free()
    print("PATRIA_MOD_OK")
    quit()

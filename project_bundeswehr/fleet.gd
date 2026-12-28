extends RefCounted

# Use the bundle's model helpers without enabling their global processing,
# spawn listeners, balancing, shop hooks or shared WEST icon replacements.
const V=Vehicle.Kind
const MODELS={
    V.AMMO:"Fuchs.glb",V.APC:"Fuchs.glb",V.MAXXPRO:"Dingo.glb",V.TRUCK:"Zetros.glb",
    V.ARTILLERY:"PzH2000.glb",V.GRAD:"MARS.glb"
}
var session
var cards
var mounts
var leopard_audio
var parts := {}
var models := {}
const PAINTED=[V.LEOPARD,V.SAM,V.EXCAVATOR]
var digger
var planes
var tree

# Resolve the launcher on the same side as the requested deployment.
# Sandbox._deploy_side performs the native spawn synchronously.
class Deployment extends Sandbox:
    var bw_sides := []
    var bw_host=false
    var bw_link

    # Native joiner orders transmit the Bradley slot but not the mod's card ID.
    # Bracket just this input, including a refused click that sends no order.
    func _tool_release(mp:Vector2) -> void:
        var card=tool.get("card",{})
        if not bw_link or not joiner_hands() or not hand._carrier(side,card) or not card.has("bw_id"):
            super._tool_release(mp)
            return
        bw_link.select_carrier(card.bw_id)
        super._tool_release(mp)
        bw_link.select_carrier("")

    func _on_jet_card() -> void:
        if side not in bw_sides:super._on_jet_card()

    func start() -> void:
        # Starting an entirely empty field reloads the client's map while
        # the host rebuilds cover in place. Deploy the chosen armies at
        # their native positions first, as when placing them by hand.
        if bw_host and units.size()==2 and units[0].is_empty() and units[1].is_empty():
            var spawns=game.cfg.sandbox_spawns
            if spawns.size()==2 and spawns[0].is_finite() and spawns[1].is_finite():
                for t in 2:_deploy_side(t)
        super.start()

    func on_round_spawned() -> void:
        for t in bw_sides:hand.identify(t,0)
        super.on_round_spawned()

    func start_general() -> void:
        # FieldGeneral organises the AI's free soldiers into new sections.
        # Exclude complete presets from that pool while the general starts.
        var held={}
        var teams={}
        for sq in game.squads:
            if not sq.has_meta(&"bw_squad") or sq.members.is_empty():continue
            teams.get_or_add(sq.team,[]).append(sq)
            for brain in sq.members:held[brain.body]=true
        if held.is_empty():
            super.start_general()
            return
        var roster=game.soldiers.duplicate()
        game.soldiers.assign(roster.filter(func(s):return not held.has(s)))
        super.start_general()
        game.soldiers.assign(roster)
        if not general:return
        for key in general.sides:
            var side=general.sides[key] if general.sides is Dictionary else key
            if not side:continue
            var squads=side.get("squads")
            if not squads is Array:continue
            for sq in teams.get(side.team,[]):
                if sq not in squads:squads.append(sq)

    func _deploy_side(t:int) -> void:
        var first=game.squads.size()
        _spawn_side(t)
        if t in bw_sides and hand is Hand:
            hand.identify(t,first)

    func _spawn_side(t:int) -> void:
        if t not in bw_sides or Vehicle.Kind.GRAD in Faction.ROSTER[Faction.Kind.BLUE]:
            super._deploy_side(t)
            return
        var stock=Faction.ROSTER[Faction.Kind.BLUE]
        var extended=stock.duplicate()
        extended.append(Vehicle.Kind.GRAD)
        Faction.ROSTER[Faction.Kind.BLUE]=extended
        super._deploy_side(t)
        Faction.ROSTER[Faction.Kind.BLUE]=stock

# Individual tray drops and replays use a separate placement path.
class Hand extends SandboxHand:
    var bw_sides := []
    var groups={}
    var carriers={}
    var updating_hulls=false
    var issuing_card={}
    var client_stock={}

    # Native inventory keeps one BRADLEY column. Count placed vehicles by
    # their selected card even before the deferred model fitting pass.
    func remaining(t):
        var counts=carriers[t].duplicate()
        for unit in sb.units[t]:
            if not is_instance_valid(unit) or not unit is Vehicle or unit.kind!=Vehicle.Kind.BRADLEY:continue
            var id=unit.get_meta(&"bw_carrier",unit.get_meta(&"bw_unit_id",""))
            if counts.has(id):counts[id]-=1
        return counts

    func _carrier(t,card):
        return t in bw_sides and card.get("tool")==CommandLayer.Tool.BRADLEY

    func _variant(t,card):
        return issuing_card.get(t,card.get("bw_id",""))

    # Native mutations use left_of() to rewrite the whole shared column.
    # Only the UI and placement limits should see the per-card balance.
    func _take(t:int,card:Dictionary,n:int) -> void:
        updating_hulls=true
        super._take(t,card,n)
        updating_hulls=false

    func _grow(t:int,card:Dictionary,n:int) -> void:
        updating_hulls=true
        super._grow(t,card,n)
        updating_hulls=false

    func drop(t:int,card:Dictionary,at:Vector3,n:int) -> Array:
        if not _carrier(t,card):return super.drop(t,card,at,n)
        var id=_variant(t,card)
        var row=Army.hull_index(Vehicle.Kind.BRADLEY)
        var available=left_of(t,card)
        var planned=sb.game.cfg.sandbox_armies[t].hulls[row]
        # Reserve the other cards while native drop grows the army for a
        # click, Shift or Ctrl. Only the selected variant can use this stock.
        var reserved=left[t].hulls[row]-available
        left[t].hulls[row]=available
        var made=super.drop(t,card,at,n)
        left[t].hulls[row]+=reserved
        for v in made:v.set_meta(&"bw_carrier",id)
        var extra=made.size()-available
        if extra>0:
            # A Marder-only army has no split until the first extra vehicle.
            if not carriers.has(t):carriers[t]={"":planned}
            carriers[t][id]=carriers[t].get(id,0)+extra
        return made

    func scatter(t:int,card:Dictionary,c:Vector3,r:float) -> Array:
        if not _carrier(t,card):return super.scatter(t,card,c,r)
        if left_of(t,card)<=0:return []
        var made=super.scatter(t,card,c,r)
        for v in made:v.set_meta(&"bw_carrier",_variant(t,card))
        return made

    func drop_rest(t:int,at:Vector3) -> Array:
        if not carriers.has(t):return super.drop_rest(t,at)
        var counts=remaining(t)
        var made=super.drop_rest(t,at)
        for v in made:
            if not v is Vehicle or v.kind!=Vehicle.Kind.BRADLEY:continue
            for id in counts:
                if counts[id]>0:
                    v.set_meta(&"bw_carrier",id)
                    counts[id]-=1
                    break
        return made

    # Inspect only the just-created squads. Never infer identity from a
    # depleted squad later in the fight.
    func identify(t,first):
        if t>=sb.game.cfg.sandbox_armies.size():return
        var army=sb.game.cfg.sandbox_armies[t]
        var planned=army.get("formations")
        if not planned:return
        var pending=planned.duplicate()
        for i in range(sb.game.squads.size()-1,first-1,-1):
            var sq=sb.game.squads[i]
            if sq.team!=t:continue
            if sq.has_meta(&"bw_squad"):
                pending.erase(groups.get(sq.get_meta(&"bw_squad")))
                continue
            var kinds=sq.get_meta(&"made_kinds",[])
            if kinds.is_empty():kinds=sq.members.map(func(b):return b.body.cls.kind)
            for group in pending:
                if kinds==group.roster:
                    sq.set_meta(&"made_kinds",group.roster.duplicate())
                    group.delivered(sq)
                    pending.erase(group)
                    break

    func left_of(t:int,card:Dictionary) -> int:
        if not updating_hulls and _carrier(t,card):
            var id=_variant(t,card)
            if client_stock.has(t):return client_stock[t].get(id,0)
            # Marder-only armies have no Wiesel plan. Never offer their
            # native stock on any empty variant card.
            if not carriers.has(t):
                return 0 if id!="" else super.left_of(t,card)
            var available=remaining(t).get(id,0)
            return clampi(available,0,super.left_of(t,card))
        var group=groups.get(card.get("bw_id"))
        if not group or t not in bw_sides:return super.left_of(t,card)
        var count=left[t].total_men()
        for kind in group.roster:
            count=mini(count,int(left[t].men[kind]/group.roster.count(kind)))
        return count

    func preset(t:int,def:int,at:Vector3) -> Array:
        var group=groups.get(sb.tool.get("preset",{}).get("bw_id"))
        if not group or t not in bw_sides:return super.preset(t,def,at)
        var by_kind={}
        for c in AutoBattle.cards(Faction.Kind.BLUE,true):
            if not c.vehicle:by_kind[c.kind]=c
        var picks=[]
        for kind in group.roster:
            if not by_kind.has(kind):return []
            picks.append([by_kind[kind],1])
        var made=super.squad(t,picks,at)
        if not made.is_empty():
            var sq=SandboxHand._squad_of(made)
            if sq:
                sq.set_meta(&"made_kinds",group.roster.duplicate())
                group.delivered(sq)
        return made

    func _hull(t:int,row:int,at:Vector3,face:Vector3,taken:Array) -> Vehicle:
        if t not in bw_sides or row!=Army.hull_index(Vehicle.Kind.GRAD) or Vehicle.Kind.GRAD in Faction.ROSTER[Faction.Kind.BLUE]:
            return super._hull(t,row,at,face,taken)
        var stock=Faction.ROSTER[Faction.Kind.BLUE]
        var extended=stock.duplicate()
        extended.append(Vehicle.Kind.GRAD)
        Faction.ROSTER[Faction.Kind.BLUE]=extended
        var vehicle=super._hull(t,row,at,face,taken)
        Faction.ROSTER[Faction.Kind.BLUE]=stock
        return vehicle

var deployment
var hand

func install_sandbox(sb):
    if not is_instance_valid(sb) or sb.get_script()!=Sandbox:return false
    if not is_instance_valid(sb.hand) or sb.hand.get_script()!=SandboxHand:return false
    deployment=sb
    session.data.swap(sb,Sandbox,Deployment)
    sb.bw_sides=session.sides.duplicate()
    sb.bw_host=session.wiesel.link!=null and not session.wiesel.client()
    hand=sb.hand
    session.data.swap(hand,SandboxHand,Hand)
    hand.bw_sides=session.sides.duplicate()
    hand.groups=session.barracks_cards
    for side in session.wiesel.plan:
        var row=session.wiesel.plan[side]
        hand.carriers[side]={"":row[0]}
        var ids=session.wiesel.registry.definitions.keys()
        for i in range(1,row.size()):
            hand.carriers[side][ids[i-1]]=row[i]
    if session.wiesel.link:
        sb.bw_link=session.wiesel.link
        sb.bw_link.bind_hand(hand)
    return true

func start(owner):
    session=owner
    var library=owner.api.load_script("fleet_cards.gd")
    var visual=owner.api.load_script("mounts.gd")
    if not library or not visual:return false
    cards=library.new()
    cards.setup(owner.api)
    mounts=visual.new()
    var audio_script=owner.api.load_script("leopard_audio.gd")
    if audio_script:leopard_audio=audio_script.new()
    var paint=owner.api.load_script("components/digger.gd")
    if not paint:return false
    digger=paint.new()
    for kind in cards.by_kind:
        if kind in PAINTED:continue
        var spec=cards.CARDS[cards.by_kind[kind]]
        var service=owner.service(spec[1])
        var script=service.load_script("main.gd")
        if not script:return false
        var p=script.new()
        parts[kind]=p
        p.api=service
        if not _prepare(p,kind,service):
            owner.api.log_error("Missing or incompatible model · "+spec[0])
            return false
    var air=owner.service("tornado")
    var aircraft=air.load_script("main.gd")
    if not aircraft:return false
    planes=aircraft.new()
    planes.template=air.load_gltf("Tornado.glb")
    if not planes.template:return false
    planes.template.name="BundeswehrTornado"
    planes.template.rotation.y=PI/2.0
    planes.template.scale=Vector3.ONE*(16.83/165.7162)
    planes.template.position.z=-0.3643
    tree=owner.get_tree()
    tree.node_added.connect(_added)
    for n in owner.game.get_children():
        if n is Bomber:_plane(n.get_node_or_null("Model"))
    return true

func _prepare(p,kind,a):
    match kind:
        V.GRAD:
            p.launcher_script=a.load_script("launcher.gd")
            if not p.launcher_script:return false
            p.template=a.load_gltf(MODELS[kind])
        V.STRYKER:
            p.wheels=a.load_script("wheels.gd")
            var audio=a.load_script("sound.gd")
            var bridge=a.load_script("game.gd")
            if not audio or not bridge or not p.wheels:return false
            p.audio_adapter=audio.new()
            p.bridge=bridge.new()
            p._load_shots()
            return p.load_models()
        V.BLACKHAWK:
            p._mod_init(a)
        V.APACHE:
            var model=a.load_script("model.gd")
            var game=a.load_script("game.gd")
            if not model or not game:return false
            p.game=game.new()
            p.game.data=session.data
            var source=a.load_gltf("Tiger.glb")
            if source:p.template=model.new().build(source)
        V.ARTILLERY:
            p.networked=session.networked
            var range_script=a.load_script("range.gd")
            var figures=a.load_script("figures.gd")
            if not range_script or not figures:return false
            p.figures=figures.new()
            p.mark=a.load_texture("PzH2000-Mark.png")
            if not p.mark:return false
            p.artillery_range=range_script.new()
            p.template=a.load_gltf(MODELS[kind])
        V.TRUCK:
            var match_truck=a.load_script("game.gd")
            if not match_truck:return false
            p.bridge=match_truck.new()
            p.template=a.load_gltf(MODELS[kind])
        _:
            p.template=a.load_gltf(MODELS[kind])
    return is_instance_valid(p.template)

func _added(n):
    if n is HeavyArtilleryShell:
        _fit_pzh_shell.call_deferred(n)
    if n is GradRocket:
        # launch() assigns the shooter after the projectile enters the tree.
        _fit_rocket.call_deferred(n)
    if n is Node3D and n.scene_file_path in [planes.AIRFRAME,"res://Assets/Vehicles/Bomber/b52.scn"]:_plane.call_deferred(n)

func _fit_rocket(rocket):
    if not session or not is_instance_valid(rocket) or rocket.get_script()!=GradRocket:return
    if rocket.net_cosmetic or not rocket.live or not session.owns(rocket.team):return
    if not is_instance_valid(rocket._game) or rocket._game!=session.game:return
    var v=rocket.shooter
    if not is_instance_valid(v) or not v is Vehicle or v.net_puppet:return
    if models.get(v.get_instance_id())!=V.GRAD or v.team!=rocket.team:return
    session.data.swap(rocket,GradRocket,MarsRocket)

func _fit_pzh_shell(shell):
    if not session or not is_instance_valid(shell) or shell.get_script()!=HeavyArtilleryShell:return
    if shell.net_cosmetic or not shell.live or shell.get_meta(&"bw_calibre_mm",0)!=155:return
    if shell._game!=session.game or not session.owns(shell.team):return
    var v=shell.shooter
    if not is_instance_valid(v) or not v is Vehicle or v.net_puppet or v.team!=shell.team:return
    if models.get(v.get_instance_id())!=V.ARTILLERY:return
    session.data.swap(shell,HeavyArtilleryShell,PzhShell)

# Only the impacting projectile sees this adapter, and only for the duration of
# its native burst. Keep the engine's hit attribution, cover, FX and network
# events. Never apply a second blast or modify global explosion presets.
class ArtilleryImpact extends Node:
    var world
    var damage_scale:float

    func _init(game,scale_damage:float):
        world=game
        damage_scale=scale_damage

    func apply_blast(at,team,source,lethal,radius,damage,armour=0.0,skip=null,fling=1.0,steel=true,sure=0.0):
        world.apply_blast(at,team,source,lethal*1.25,radius*1.25,damage*damage_scale,armour,skip,fling,steel,sure)

    func on_explosion(at,team,normal=Vector3.UP,size=1.0,kind=0,db=0.0,shock=false,air=false,frag_seed=-1,drone=false,tint=Color.WHITE,struck=false):
        world.on_explosion(at,team,normal,size*1.5,kind,db,shock,air,frag_seed,drone,tint,struck)

class PzhShell extends HeavyArtilleryShell:
    func _burst(at: Vector3, normal: Vector3, on: Object = null) -> void:
        if net_cosmetic or not live or not is_instance_valid(_game):
            super._burst(at,normal,on)
            return
        var impact=ArtilleryImpact.new(_game,1.5)
        _game=impact
        super._burst(at,normal,on)
        _game=impact.world
        impact.free()

class MarsRocket extends GradRocket:
    func _burst(at: Vector3, normal: Vector3, on: Object = null) -> void:
        if net_cosmetic or not live or not is_instance_valid(_game):
            super._burst(at,normal,on)
            return
        var impact=ArtilleryImpact.new(_game,2.0)
        _game=impact
        super._burst(at,normal,on)
        _game=impact.world
        impact.free()

func _plane(model):
    if not session or not is_instance_valid(model) or not model.is_inside_tree():return
    var jet=model.get_parent()
    if jet is Bomber and not jet.nuke and session.owns(jet.team):
        planes._dress(model)

func fit(v):
    var kind=v.kind
    if not session.owns(v.team):return
    var id=v.get_instance_id()
    if kind in PAINTED:
        if kind==V.LEOPARD and leopard_audio:leopard_audio.attach(v,session)
        if kind==V.EXCAVATOR:
            if not digger.painted.has(id):digger._attach(v)
        elif kind==V.LEOPARD or session.vehicle._is_gepard(v):
            session.vehicle._paint_vehicle(v,id,kind==V.SAM)
        models[id]=kind
        return
    if not parts.has(kind):return
    if models.has(id):return
    if kind in [V.APACHE,V.BLACKHAWK] and _bosch_heli(v):return
    var p=parts[kind]
    match kind:
        V.STRYKER:mounts.patria(p,v)
        V.ARTILLERY:mounts.artillery(p,v)
        V.GRAD:mounts.mars(p,v)
        V.BLACKHAWK:
            if p._eligible(v):p._attach(v)
        _:p._attach(v)
    if p.rigs.has(id):models[id]=kind

# Bosch reuses the game's Apache and Black Hawk hulls. A client may only
# have the replicated name, or receive the identity after the initial fit.
func _bosch_heli(v):
    var label=String(v.name)
    if v.kind==V.BLACKHAWK:
        return v.has_meta(&"mh6_train") or "LittleMH6" in label
    return v.has_meta(&"ah1z_train") or v.has_meta(&"ah1z_gunship") or "AH1Z" in label \
        or v.has_meta(&"ah6_train") or v.has_meta(&"ah6_gunship") or "LittleAH6" in label \
        or v.has_meta(&"apache_gunship") or "ApacheGunship" in label

func _valid(r,k):
    if not is_instance_valid(r.v) or not r.v.is_inside_tree() or r.v.dead or r.v.kind!=k or not session.owns(r.v.team):return false
    if k==V.ARTILLERY:return parts[k]._valid(r)
    if not is_instance_valid(r.art):return false
    match k:
        V.GRAD:return is_instance_valid(r.gun) and r.v.launcher==r.gun
        V.APACHE,V.BLACKHAWK:
            return is_instance_valid(r.f) and r.v.heli==r.f and is_instance_valid(r.f._rotor) and is_instance_valid(r.f._tail) and not _bosch_heli(r.v)
        V.MAXXPRO:return is_instance_valid(r.muzzle) and is_instance_valid(r.v._mg_barrel) and is_instance_valid(r.v._mg)
        V.TRUCK:return parts[k]._eligible(r.v)
    return true

# The component is kept outside the tree to avoid global stock vehicle hooks.
func physics(dt):
    var p=parts.get(V.ARTILLERY)
    if not is_instance_valid(p) or p.rigs.is_empty():return
    for r in p.rigs.values():
        if _valid(r,V.ARTILLERY):
            p.step(r,dt)

func tick(dt):
    var active={}
    for id in models.keys():
        var k=models[id]
        if k in PAINTED:
            var v=instance_from_id(id)
            if is_instance_valid(v) and v.is_inside_tree() and not v.dead and v.kind==k and session.owns(v.team):
                active[id]=true
            else:
                _remove(id)
            continue
        var p=parts[k]
        var r=p.rigs[id]
        if not _valid(r,k):
            _remove(id)
            continue
        match k:
            V.ARTILLERY:continue # Updated during physics.
            V.BLACKHAWK:
                r.main.rotation.y=r.f._rotor.rotation.y
                r.tail.rotation.x=r.f._tail.rotation.x
            V.STRYKER:
                mounts.detail(p,r)
                p._animate(r,dt)
            _:p._animate(r,dt)
    session.vehicle._clear_leopards(active)
    var cmd=session.game.command
    var own=is_instance_valid(cmd) and (session.sandbox_mode or (session.owns(cmd.team) and not cmd.spectating))
    var artillery=parts[V.ARTILLERY]
    if own and session.owns(cmd.team) and not artillery.rigs.is_empty():
        artillery._sync_marks(session.game)
    elif artillery.mark_cmd:
        artillery._restore_marks()
    cards.selection(cmd if own else null,models,artillery)
    if not session.sandbox_mode:cards.shop(cmd.get("_rts_sidebar") if own else null)

func _remove(id):
    var k=models[id]
    if k in PAINTED:
        if k==V.LEOPARD and leopard_audio:leopard_audio.detach(instance_from_id(id),session)
        if k==V.EXCAVATOR and digger.painted.has(id):digger._remove(id)
        models.erase(id)
        return
    var p=parts[k]
    match k:
        V.ARTILLERY:p._restore(id)
        V.GRAD:p._release(id)
        _:p._remove(id)
    models.erase(id)

func stop():
    if is_instance_valid(hand) and hand.get_script()==Hand:
        session.data.swap(hand,SandboxHand,SandboxHand)
    if is_instance_valid(deployment) and deployment.get_script()==Deployment:
        session.data.swap(deployment,Sandbox,Sandbox)
    if cards:cards.clear()
    if tree and tree.node_added.is_connected(_added):tree.node_added.disconnect(_added)
    if is_instance_valid(planes):
        for id in planes.replacements.keys():planes._restore(id)
    for id in models.keys():_remove(id)
    session=null
    dispose()

# On application exit the game tree already owns and releases all mounted
# models. The off-tree helper nodes and their GLB templates are ours.
func dispose():
    if is_instance_valid(planes):
        if is_instance_valid(planes.template):planes.template.free()
        planes.free()
    for k in parts:
        var p=parts[k]
        if k==V.ARTILLERY:p._restore_marks()
        if k==V.STRYKER:
            for model in p.models:
                if is_instance_valid(model):model.free()
        else:
            if k==V.BLACKHAWK:
                for piece in p.mg3.values():
                    if is_instance_valid(piece):piece.free()
            if is_instance_valid(p.template):p.template.free()
        p.free()
    parts.clear()

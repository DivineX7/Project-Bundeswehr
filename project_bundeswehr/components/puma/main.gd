extends RefCounted

var api
var units
var types={}
var assets={}
var bank=[]
var rigs={}
var output
var mixer
var original
var sync

func setup(service,carriers):
    api=service
    units=carriers

func prepare() -> bool:
    if not assets.is_empty():return true
    for part in ["shape","rig","sound","fx","vehicle","mixer","sync"]:
        var script=api.load_script(part+".gd")
        if not script:return false
        types[part]=script
    bank=types.sound.library(api)
    if bank.is_empty():return false
    var loader=types.rig.new()
    assets=loader.library(api)
    loader.free()
    if assets.is_empty():return false
    sync=types.sync.new()
    units.session.game.child_entered_tree.connect(_projectile)
    return true

func _copy_state(a,b):
    for prop in original.get_script().get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            b.set(prop.name,a.get(prop.name))

func _audio():
    var audio=units.session.game.get("audio")
    if audio==output and mixer and audio.vehicles==mixer:return
    _restore_audio()
    if not is_instance_valid(audio) or not is_instance_valid(audio.get("vehicles")):return
    if audio.vehicles.get_script().resource_path!="res://scripts/fx/vehicle_sound.gd":return
    output=audio
    original=audio.vehicles
    mixer=types.mixer.new(audio)
    _copy_state(original,mixer)
    audio.vehicles=mixer

func _restore_audio():
    if is_instance_valid(output) and mixer and output.vehicles==mixer:
        _copy_state(mixer,original)
        output.vehicles=original
    mixer=null
    original=null
    output=null

func fit(v) -> bool:
    if v.get_script()!=Vehicle or not prepare():return false
    var base=v.get_node_or_null("Model")
    if not base or not is_instance_valid(v._mg) or not is_instance_valid(v._mg_muzzle):return false
    if v.bay and v.bay.get_script()!=TroopBay:return false
    var sprung=base.get_node_or_null("Sprung")
    var rig=types.rig.new()
    for part in base.find_children("*","MeshInstance3D",true,false):
        if part.layers:rig.saved_layers[part]=part.layers
    # Match the detached Bradley roof strip without hiding selection marks.
    for child in v.get_children():
        if child is MeshInstance3D and child.mesh and child.layers!=0:
            var box:AABB=child.transform*child.get_aabb()
            if box.size.is_equal_approx(Vector3(.92,.03,.30)) and box.get_center().distance_to(Vector3(0,2.27,2.18))<.05:
                rig.saved_layers[child]=child.layers
    var data=units.session.data
    data._swap_hull(v,types.vehicle.Puma)
    if v.bay:data.swap(v.bay,TroopBay,types.vehicle.Bay)
    v.bw_rig=rig
    v.bw_kit=data.profiles.mg_kit()
    v.bw_kit.fire_interval=.075
    v.bw_kit.mag_size=200
    v.bw_kit.damage=16.
    v.bw_kit.muzzle_scale=.65
    var counts=v.get_meta(&"bw_puma_ammo",[200,1800,0.])
    v.bw_belt=counts[0]
    v.bw_spare=counts[1]
    v.bw_rest=counts[2]
    _store(v)
    for part in rig.saved_layers:part.layers=0
    (sprung if sprung else base).add_child(rig)
    rig.build(v,assets,types.shape,types.fx,types.sound,bank,data.effects_bus())
    rigs[v.get_instance_id()]=rig
    _audio()
    return true

func _store(v):
    var a=v.hull_ammo
    if not a:return
    if v.bw_store.is_empty() or v.bw_store[0]!=a:
        v.bw_store=[a,a.stow_max,a.tows_max]
        units.session.data.resize_store(v,a,maxi(0,360-a.belt_size(v.kind)),2)
    elif not v.net_puppet and (a.stow>v.bw_before[0] or a.tows>v.bw_before[1]):
        v.bw_spare=types.vehicle.RESERVE
    v.bw_before=[a.stow,a.tows]

func _projectile(node):
    if not rigs.is_empty() and (node is CannonShell or node is Rocket):
        _round.call_deferred(node)

func _round(node):
    if not is_instance_valid(node) or not node.is_inside_tree() or not is_instance_valid(node.shooter):return
    var rig=rigs.get(node.shooter.get_instance_id())
    if not is_instance_valid(rig):return
    var local=not node.net_cosmetic and not node.shooter.net_puppet
    if node.get_script()==CannonShell and local:
        # Calibre is a multiplier in Defilade. The 25 mm IFV uses 0.85.
        units.session.data.swap(node,CannonShell,types.vehicle.Round)
        node.calibre=1.
        node.bw_rig=rig
    elif node is Rocket and node.tow:
        if node.get_script()==Rocket and local:
            units.session.data.swap(node,Rocket,types.vehicle.Missile)
            node.bw_rig=rig
        if rig.active:rig.fx.follow(node)

func tick(dt):
    if not sync:return
    if not rigs.is_empty():_audio()
    var audio=units.session.game.get("audio")
    var enabled=is_instance_valid(audio) and audio.enabled
    for id in rigs.keys():
        var rig=rigs[id]
        if not is_instance_valid(rig) or not is_instance_valid(rig.source):
            rigs.erase(id)
            continue
        if not rig.is_inside_tree() or rig.source.is_queued_for_deletion():continue
        if not rig.source.dead:_store(rig.source)
        rig.tick(dt,enabled)
    if units.link:sync.tick(units.link,rigs,dt)
    if rigs.is_empty() and mixer:_restore_audio()

func close():
    var game=units.session.game
    if is_instance_valid(game) and game.child_entered_tree.is_connected(_projectile):
        game.child_entered_tree.disconnect(_projectile)
    _restore_audio()
    for rig in rigs.values():
        if not is_instance_valid(rig) or not is_instance_valid(rig.source):continue
        var v=rig.source
        var data=units.session.data
        if v.get_script()==types.vehicle.Puma:
            v.set_meta(&"bw_puma_ammo",[v.bw_belt,v.bw_spare,v.bw_rest])
            if not v.bw_store.is_empty() and v.hull_ammo==v.bw_store[0]:
                data.resize_store(v,v.hull_ammo,v.bw_store[1],v.bw_store[2])
            if v.bay and v.bay.get_script()==types.vehicle.Bay:
                data.swap(v.bay,TroopBay,TroopBay)
            data._swap_hull(v,Vehicle)
            v.set_meta(&"bw_carrier","bw_puma_s1")
            v.remove_meta(&"bw_unit_id")
        rig.restore()
    rigs.clear()
    if is_instance_valid(assets.get("art")):assets.art.free()
    assets.clear()
    bank=[]
    sync=null

func dossier(v,card,spec,icon):
    var a=v.hull_ammo
    var rows=[]
    if a and v.get("bw_belt")!=null:
        var native=card.vm.get("arms",[])
        var arm=native[0].get("arm",1) if native is Array and not native.is_empty() else 1
        var ammo=v.get_meta(&"bw_puma_readout",[v._mg_belt,a.stow,v._mg_reload>0,v.bw_belt,v.bw_spare,v.bw_rest>0,a.tows])
        rows.append({"word":"MK30  %d + %d"%[ammo[0],ammo[1]],"arm":arm,"frac":float(ammo[0])/maxi(1,a.belt_size(v.kind)),"changing":ammo[2]})
        rows.append({"word":"MG4  %d + %d"%[ammo[3],ammo[4]],"arm":arm,"frac":float(ammo[3])/200.,"changing":ammo[3]==0 and ammo[5]})
        var wait=ceili(maxf(0.,HullReadout.guns(v).tow)) if ammo[6]>0 else 0
        rows.append({"word":"MELLS  %d s"%wait if wait else "MELLS","arm":2,"n":ammo[6],"max":2,"look":0,"fill":0.})
        if native is Array:
            for row in native:
                var word=str(row.get("word","")).to_upper()
                if "CRATE" in word or "KISTE" in word:rows.append(row)
    if card.vm.get("name")==spec.title and card.vm.get("photo")==icon and card.vm.get("arms")==rows:return
    var view=card.vm.duplicate()
    view.name=spec.title
    view.photo=icon
    view.notes=spec.note
    view.arms=rows
    card.show_hull(view)

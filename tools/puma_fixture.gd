extends RefCounted

# Exercise the shipped GLBs and effects in a real SceneTree, without game files.
const FOLDER="res://../project_bundeswehr/components/puma/"

class Bay:
    var door=0.
    var door_want=0.
    var _moving={}
    var _exit_queue=[]
    var _walk_in={}
    var _walk_out={}
    func aboard():return 6

class Hull extends Node3D:
    var bay=Bay.new()
    var _mg=Node3D.new()
    var _mg_barrel=Node3D.new()
    var _mg_muzzle=Marker3D.new()
    var hull_ammo={"tows":2}
    var net_puppet=false
    var dead=false
    var hp=500.

class Missile extends Node3D:
    var live=true

func load_gltf(file):
    var doc=GLTFDocument.new()
    var state=GLTFState.new()
    if doc.append_from_file(ProjectSettings.globalize_path(FOLDER+file).simplify_path(),state)!=OK:return null
    return doc.generate_scene(state)

func load_audio(file):
    return AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(FOLDER+file).simplify_path())

func verify(root):
    var rig=load(FOLDER+"rig.gd").new()
    var audio=load(FOLDER+"sound.gd")
    var assets=rig.library(self)
    var sounds=audio.library(self)
    assert(not assets.is_empty() and sounds.size()==21)
    assert(sounds[1].get_length()>7.5 and sounds[2].get_length()>5.9)
    for i in [1,2,3,4,12]:assert(sounds[i].loop_mode==AudioStreamWAV.LOOP_FORWARD)
    var hull=Hull.new()
    root.add_child(hull)
    hull.add_child(hull._mg)
    hull._mg.add_child(hull._mg_barrel)
    hull._mg_barrel.add_child(hull._mg_muzzle)
    var parent=Node3D.new()
    hull.add_child(parent)
    parent.add_child(rig)
    rig.build(hull,assets,load(FOLDER+"shape.gd"),load(FOLDER+"fx.gd"),audio,sounds,&"Master")
    assert(rig.wheels.size()==16 and rig.tracks.size()==2)
    assert(rig.ports.map(func(p):return str(p.name))==["MK30","MG4","TubeA","TubeB"])
    for part in rig.geo:
        assert(rig.geo[part].size()==4)
        for i in 4:assert(rig.geo[part][i].get_surface_count()>0)
    for i in [1,2,0]:
        rig.set_lod(i)
        for part in rig.geo:assert(part.mesh==rig.geo[part][i])
    rig.tick(.01,true)
    hull._mg.rotation.y=.36
    hull._mg_barrel.rotation.x=.15
    hull.position.z=-.2
    rig.tick(.05,true)
    assert(hull._mg_muzzle.global_position.is_equal_approx(rig.ports[0].global_position))
    assert(is_equal_approx(rig.turret.rotation.y,.36) and is_equal_approx(rig.cannon.rotation.x,.15))
    assert(rig.wheels[0][0].rotation.x!=0. and rig.tracks[0][0].uv1_offset.y!=0.)
    for i in 4:
        rig.fire(i)
        assert(rig.fx.bursts.any(func(e):return e[0].get_parent()==rig.ports[i]))
    assert(not rig.rockets[0].visible and not rig.rockets[1].visible)
    for i in 7:rig.fire(1)
    assert(rig.sounds.mg4_count==8)
    var rocket=Missile.new()
    root.add_child(rocket)
    rig.fx.follow(rocket)
    rocket.global_position=Vector3(1.,2.,-3.)
    rig.tick(.04,true)
    assert(rig.fx.missiles[0][0].global_position==rocket.global_position)
    assert(rig.tube.position.z>0.)
    rocket.free()
    hull.bay.door_want=1.
    for i in 25:rig.tick(.1,true)
    assert(rig.fx.missiles.is_empty() and is_equal_approx(rig.ramp.rotation.x,1.63))
    assert(rig.speed==0. and rig.start_time>2. and is_equal_approx(rig.sounds.beds[1].pitch_scale,1.))
    hull.bay.door_want=0.
    for i in 21:rig.tick(.1,true)
    assert(is_zero_approx(rig.ramp.rotation.x))
    hull.hp=150.
    rig.tick(.1,true)
    assert(rig.decals.size()==1 and not rig.fx.sprites.is_empty())
    hull.dead=true
    rig.tick(.1,true)
    assert(rig.destroyed and rig.fallback.visible and rig.get_parent()==hull)
    for part in rig.geo:assert(part.mesh==rig.geo[part][3])
    hull.dead=false
    hull.hp=500.
    rig.tick(.1,true)
    assert(not rig.destroyed and rig.get_parent()==parent and rig.decals.is_empty())
    rig.restore()
    hull.free()
    assets.art.free()
    print("PUMA_RIG_OK")
    return true

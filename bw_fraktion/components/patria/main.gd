extends Node

var api
var bridge
var audio_adapter
var wheels
var models := []
var rigs := {}

func load_models() -> bool:
    # All parts use the same camouflage. Only the near model embeds the texture.
    var paint: Material
    for level in 3:
        var scene = api.load_gltf("Patria-LOD%d.glb" % level)
        if not scene: return false
        var hull = scene if scene.name == "Hull" else scene.find_child("Hull",true,false)
        if not hull or not hull.has_node("Turret/Gun/Muzzle") or not hull.has_node("Ramp") or not hull.has_node("WheelR1"):
            scene.free()
            return false
        if level == 0:
            paint = hull.mesh.surface_get_material(0)
        else:
            for path in [".","Ramp","Turret","Turret/Gun","WheelR1"]:
                hull.get_node(path).mesh.surface_set_material(0,paint)
        if hull != scene:
            hull.get_parent().remove_child(hull)
            scene.free()
        models.append(hull)
    return true

func _remove(id):
    var r = rigs[id]
    rigs.erase(id)
    if is_instance_valid(r.v):
        if audio_adapter and r.get("native",false): audio_adapter.detach(r.v)
    for m in r.hidden:
        if is_instance_valid(m) and m.layers==0: m.layers = r.hidden[m]
    if is_instance_valid(r.muzzle): r.muzzle.position = r.original
    if is_instance_valid(r.art):
        r.art.hide()
        r.art.queue_free()

var shots: Array[AudioStream] = []

func _load_shots():
    for index in [2,1,3,4]:
        var path = "res://Assets/Audio/gunfire/50_25_hills_42_shot%02d.wav" % index
        if ResourceLoader.exists(path):
            var sample = ResourceLoader.load(path) as AudioStream
            if sample: shots.append(sample)
    api.log_info("Patria .50 samples loaded: %d" % shots.size())

func _play_shot(db: float, id: int) -> bool:
    if shots.is_empty() or not rigs.has(id): return false
    var r = rigs[id]
    if not is_instance_valid(r.tip) or not r.tip.is_inside_tree(): return false
    var pool: Array = r.voices
    var speaker: AudioStreamPlayer3D
    if pool.size() < 8:
        speaker = AudioStreamPlayer3D.new()
        speaker.bus = bridge.effects_bus()
        speaker.unit_size = 34.0
        speaker.max_distance = 420.0
        speaker.max_db = -5.0
        r.art.add_child(speaker)
        speaker.top_level = true
    else:
        speaker = pool.pop_front()
        speaker.stop()
    pool.append(speaker)
    speaker.global_position = r.tip.global_position
    speaker.stream = shots[r.sequence % shots.size()]
    speaker.volume_db = -5.0 + db
    speaker.pitch_scale = [1.12,1.08,1.15,1.10,1.13][r.sequence % 5]
    speaker.play()
    if r.sequence == 0:
        api.log_info("Patria muzzle audio requested: %s" % speaker.stream.resource_path)
    r.sequence += 1
    return true

func _animate(r,dt):
    if not r.sound_logged and r.sequence>0:
        for speaker in r.voices:
            if speaker.playing and speaker.get_playback_position()>0:
                api.log_info("Patria muzzle playing: %s" % speaker.stream.resource_path)
                r.sound_logged = true
                break
    var old: Transform3D = r.pose
    var pose: Transform3D = r.v.global_transform
    r.pose = pose
    var travel := (pose.origin-old.origin).dot(-(old.basis.z+pose.basis.z).normalized())
    var turn := old.basis.z.signed_angle_to(pose.basis.z,pose.basis.y.normalized())
    if absf(travel)>maxf(2,dt*40) or absf(turn)>1.2:
        travel = 0
        turn = 0
    if absf(travel)>.0001 or r.steer!=0:
        var steer := clampf(atan(turn*4.14/travel),-.55,.55) if absf(travel)>.0001 else 0.0
        r.steer = move_toward(r.steer,steer,dt*3)
        r.roll = wrapf(r.roll-travel/.692,-PI,PI)
        wheels.pose(r.wheels,r.roll,r.steer)
    if is_instance_valid(r.yaw): r.turret.rotation.y = r.yaw.rotation.y
    elif r.v.get("_mg_yaw") is float: r.turret.rotation.y = r.v._mg_yaw
    if is_instance_valid(r.barrel): r.gun.rotation.x = r.barrel.rotation.x
    if is_instance_valid(r.muzzle) and r.muzzle.is_inside_tree():
        if not r.muzzle.global_position.is_equal_approx(r.tip.global_position):
            r.muzzle.global_position = r.tip.global_position
    var bay = r.v.get("bay")
    r.hold = maxf(0,r.hold-dt)
    if is_instance_valid(bay):
        var count = bay.aboard() if bay.has_method("aboard") else -1
        var moving = bay.get("_moving")
        if bay.get("dismounting") or ((moving is Array or moving is Dictionary) and not moving.is_empty()) or (r.count>=0 and count!=r.count):
            r.hold = 1.5
        r.count = count
    if absf(travel)>maxf(.01,dt*.65): r.hold = 0
    r.ramp.rotation.x = move_toward(r.ramp.rotation.x,2.2 if r.hold>0 else 0.0,dt*3)

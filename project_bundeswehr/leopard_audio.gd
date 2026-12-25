extends RefCounted

# The tank still fires one round every 95 ms. Pack the two sounds into
# one clip so their spacing is independent of frame rate and time scale.
var clips: Array[AudioStreamWAV] = []
var prepared := false

func prepare(uniform):
    if prepared:return
    prepared = true
    var shots = uniform.load_mg3_samples()
    if shots.is_empty():return
    for shot in shots:
        if shot.format!=AudioStreamWAV.FORMAT_16_BITS or shot.stereo or shot.mix_rate!=48000 or shot.data.size()!=52896:
            return
    var delay = 2*roundi(48000*0.05)
    for i in shots.size():
        var first = shots[i].data
        var second = shots[(i+1)%shots.size()].data
        var pcm = first.slice(0,delay)
        pcm.append_array(second)
        for j in range(delay,first.size(),2):
            var value = pcm.decode_s16(j)+first.decode_s16(j)
            pcm.encode_s16(j,clampi(value,-32768,32767))
        var clip = AudioStreamWAV.new()
        clip.format = AudioStreamWAV.FORMAT_16_BITS
        clip.mix_rate = 48000
        clip.data = pcm
        clips.append(clip)

func attach(v,session):
    if v.get_script()!=Vehicle or v.net_puppet:return
    prepare(session.uniform)
    if clips.is_empty():return
    session.data.swap(v,Vehicle,Leopard)
    v.bw_session = session
    v.bw_clips = clips

func detach(v,session):
    if not is_instance_valid(v) or v.get_script()!=Leopard:return
    for voice in v.bw_sound.voices:
        if is_instance_valid(voice):
            voice.stop()
            voice.queue_free()
    session.data.swap(v,Vehicle,Vehicle)

class Leopard extends Vehicle:
    var bw_session
    var bw_clips
    var bw_sound := {"voices":[],"sequence":0,"start":0,"last_shot":-1}

    func _shoot_mg_at(origin: Vector3, at: Vector3, smoke_every: int, reach: float = Soldier.MUZZLE_RANGE, sound: int = -1, sound_db: float = 0.0) -> bool:
        if sound==Game.Sfx.HULL_COAX and kind==Vehicle.Kind.LEOPARD and not dead and not net_puppet \
                and is_instance_valid(bw_session) and bw_session.owns(team) \
                and is_instance_valid(game.audio) and game.audio.enabled:
            if bw_session.uniform.play_mg3(bw_sound,origin,bw_clips,sound_db,2):
                sound_db = -80.0
        return super._shoot_mg_at(origin,at,smoke_every,reach,sound,sound_db)

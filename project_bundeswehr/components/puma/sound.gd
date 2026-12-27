extends Node3D

# Native IFV and TOW fire already go through Defilade's positional audio.
# Never add a second report, or change any listener or bus settings.
const FILES=["01_Motorstart","02_Leerlauf","03_Fahrt","04_Ketten","05_Turmantrieb","06_Rampe_auf","07_Rampe_zu","","09_MG4","","11_Treffer","12_Zerstoerung","13_Brand","14_Schritt"]
const MG4=8
const MG4_PITCH=[1.,.983,1.014,.997,1.005,.982,1.017,.992,1.02,.985,1.006,1.021,.983,.976,1.001,1.017,1.,1.009,.982]
var clips=[]
var beds={}
var ones=[]
var mg4_count=0
var out_bus=&"Master"
var audible=false

static func library(api):
    var bank=[]
    var files=FILES.duplicate()
    for take in range(2,9):
        files.append("09_MG4_%02d"%take)
    for file in files:
        if file=="":
            bank.append(null)
            continue
        var clip=api.load_audio("sounds/"+file+".wav")
        if not clip is AudioStreamWAV:return []
        if bank.size() in [1,2,3,4,12]:
            clip=clip.duplicate()
            clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
            clip.loop_end=roundi(clip.get_length()*clip.mix_rate)
        bank.append(clip)
    return bank

func setup(bank,bus):
    out_bus=bus
    clips=bank
    for i in [1,2,3,4,12]:
        var track=clips[i]
        var p=AudioStreamPlayer3D.new()
        add_child(p)
        p.bus=out_bus
        p.stream=track
        p.unit_size=8.0
        p.position=Vector3(0,1.5,-1.5) if i!=4 else Vector3(0,2.4,0.9)
        p.volume_db=-75
        p.max_db=0
        p.max_distance=135.
        beds[i]=p

func hit(i,at,db=-6.0,pitch=1.0):
    if not audible or not clips[i] or ones.size()>=24:return
    var p=AudioStreamPlayer3D.new()
    p.bus=out_bus
    add_child(p)
    p.top_level=true
    p.global_position=at
    p.max_distance=170.
    if i==MG4:
        var take=mg4_count%8
        p.stream=clips[MG4 if take==0 else FILES.size()+take-1]
        pitch*=MG4_PITCH[mg4_count%MG4_PITCH.size()]
        mg4_count+=1
    else:
        p.stream=clips[i]
    p.unit_size=11.
    p.max_db=db
    p.volume_db=db
    p.pitch_scale=pitch
    p.finished.connect(p.queue_free)
    p.play()
    ones.append(p)

func enable(on):
    if audible==on:return
    audible=on
    if on:return
    for p in ones:
        if is_instance_valid(p):
            p.stop()
            p.queue_free()
    ones.clear()
    for p in beds.values():
        p.stop()
        p.volume_db=-75.

func update(dt,motor,speed,turn,rotating,burning):
    if not audible:return
    for j in range(ones.size()-1,-1,-1):
        if not is_instance_valid(ones[j]):ones.remove_at(j)
    var effort=minf(1,absf(speed)*0.26+absf(turn)*0.73)
    # The starter plays once. The two steady recordings share the same speed curve.
    var running=smoothstep(.16,.80,motor)
    var engine_pitch=1.0+effort*.56
    var levels={1:running*(1-effort*.85)*.30,2:running*effort*.47,3:effort*.34,4:.52 if rotating else 0.,12:burning*.52}
    for i in beds:
        var p=beds[i]
        var f=lerpf(db_to_linear(p.volume_db),float(levels[i]),minf(1,dt*11))
        p.volume_db=linear_to_db(maxf(0.0001,f))
        match i:
            1:p.pitch_scale=engine_pitch
            # 2160 samples per cycle under load, 2736 at idle.
            2:p.pitch_scale=engine_pitch*(2160./2736.)
            3:p.pitch_scale=.7+effort*.48
        if f>0.001 and not p.playing:p.play()
        if f<=0.001 and p.playing:p.stop()

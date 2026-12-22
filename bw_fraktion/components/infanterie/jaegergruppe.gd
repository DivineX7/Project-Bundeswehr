extends RefCounted

const ID = "bw_jaegergruppe"
const TITLE = "Jägergruppe"
const PRICE = 390
const NOTE = "5 × G36 · MG3 · G28 · Panzerfaust 3 · Sanitäter"
const K = SoldierClass.Kind
const T = CommandLayer.Tool
const ROSTER = [K.RIFLEMAN,K.LMG,K.ROCKET,K.RIFLEMAN,K.MEDIC,
    K.RIFLEMAN,K.MARKSMAN,K.RIFLEMAN,K.RIFLEMAN]

# BLUE normalises MARKSMAN to RIFLEMAN. Correct just this delivery before
# the first simulation tick. The five regular rifles keep their standard kit.
func delivered(squad):
    if squad.members.size()!=ROSTER.size():return
    var i=ROSTER.find(K.MARKSMAN)
    var soldier=squad.members[i].body
    if soldier is Soldier and soldier.cls.kind==K.RIFLEMAN:
        var kit=SoldierClass.make(K.MARKSMAN)
        soldier.take_weapon(kit,true)
        soldier.ammo=kit.mag_size
        soldier.spare_mags=kit.mags
        soldier.grenades=kit.grenades
    if not soldier is Soldier or soldier.cls.kind!=K.MARKSMAN:return
    squad.set_meta(&"made_kinds",ROSTER.duplicate())
    squad.set_meta(&"bw_jaegergruppe",true)

func matches_squad(squad,client):
    if squad.get_meta(&"bw_jaegergruppe",false):return true
    var kinds=squad.get_meta(&"made_kinds",[])
    # Clients can receive members without the host's creation metadata.
    if kinds.is_empty() and client and squad.members.size()==ROSTER.size():
        kinds=[]
        for brain in squad.members:
            if not is_instance_valid(brain) or not is_instance_valid(brain.body) or not brain.body.cls:return false
            kinds.append(brain.body.cls.kind)
    if kinds.size()!=ROSTER.size() or kinds.count(K.RIFLEMAN)!=5:return false
    if K.LMG not in kinds or K.MARKSMAN not in kinds or K.ROCKET not in kinds or K.MEDIC not in kinds:return false
    squad.set_meta(&"bw_jaegergruppe",true)
    return true

func fit_squads(session,launchers):
    var u=session.uniform
    var marksmen={}
    for sq in session.game.squads:
        if not is_instance_valid(sq) or not session.owns(sq.team) or not matches_squad(sq,session.wiesel.client()):continue
        for brain in sq.members:
            if not is_instance_valid(brain):continue
            var s=brain.body
            if not s is Soldier or s.dead or not s.cls or s.team!=sq.team:continue
            if s.cls.kind==K.ROCKET:
                u._fit_pzf(s,launchers)
            elif s.cls.kind==K.MARKSMAN:
                var id=s.get_instance_id()
                marksmen[id]=true
                u._fit_sniper(s,id)
    for id in u.snipers.keys():
        if not marksmen.has(id):u._restore_sniper(id)

# Use the game's transparent cutouts and the same uniform atlas as the other cards.
func portrait(art,bar):
    var poses={}
    for tool in [T.RIFLEMAN,T.GUNNER,T.MARKSMAN,T.ROCKET,T.MEDIC]:
        var tex=art.icon(bar._texture_for(tool))
        if not tex:return null
        var img=tex.get_image()
        img.clear_mipmaps()
        poses[tool]=img.get_region(img.get_used_rect())
    var canvas=Image.create(512,424,false,Image.FORMAT_RGBA8)
    # Back rank, two flanks, then the three kneeling specialists.
    for slot in [[T.RIFLEMAN,207,244,184,true],[T.RIFLEMAN,309,244,184,false],
                 [T.MEDIC,128,280,185,true],[T.RIFLEMAN,386,280,185,false],
                 [T.RIFLEMAN,178,310,193,true],[T.RIFLEMAN,337,310,193,false],
                 [T.ROCKET,253,311,215,false],[T.MARKSMAN,131,363,191,true],
                 [T.GUNNER,359,368,208,false]]:
        var pose=poses[slot[0]].duplicate()
        var width=roundi(float(pose.get_width())*slot[3]/pose.get_height())
        pose.resize(width,slot[3],Image.INTERPOLATE_LANCZOS)
        if slot[4]:pose.flip_x()
        canvas.blend_rect(pose,Rect2i(Vector2i.ZERO,pose.get_size()),
            Vector2i(slot[1]-width/2,slot[2]-slot[3]))
    canvas.generate_mipmaps()
    return ImageTexture.create_from_image(canvas)

# White alpha mask for the HUD's team tint. Oak leaf beside the stock infantry sign.
func mark():
    var stock=UnitFigures.texture(Faction.Kind.BLUE,&"rifles")
    if not stock:return null
    var img=stock.get_image()
    if not img or (img.is_compressed() and img.decompress()!=OK):return null
    img.clear_mipmaps()
    img.convert(Image.FORMAT_RGBA8)
    img=img.get_region(img.get_used_rect())
    var badge=Image.create(260,192,false,Image.FORMAT_RGBA8)
    img.resize(160,118,Image.INTERPOLATE_LANCZOS)
    badge.blend_rect(img,Rect2i(Vector2i.ZERO,img.get_size()),Vector2i(1,37))
    var leaf=PackedVector2Array([Vector2(170,165),Vector2(185,126),Vector2(166,101),
        Vector2(166,86),Vector2(182,89),Vector2(174,65),Vector2(180,51),
        Vector2(196,61),Vector2(196,38),Vector2(207,30),Vector2(217,42),
        Vector2(230,19),Vector2(244,16),Vector2(250,28),Vector2(241,53),
        Vector2(257,54),Vector2(255,66),Vector2(231,80),Vector2(246,90),
        Vector2(242,102),Vector2(217,108),Vector2(228,121),Vector2(217,133),
        Vector2(198,132),Vector2(184,172)])
    for y in range(16,173):
        for x in range(166,258):
            if Geometry2D.is_point_in_polygon(Vector2(x,y),leaf):
                badge.set_pixel(x,y,Color.WHITE)
    badge.resize(130,96,Image.INTERPOLATE_LANCZOS)
    badge.fix_alpha_edges()
    badge.generate_mipmaps()
    return ImageTexture.create_from_image(badge)

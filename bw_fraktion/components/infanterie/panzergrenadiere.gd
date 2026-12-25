extends RefCounted

const ID = "bw_panzergrenadiere"
const TITLE = "Panzergrenadiere"
const PRICE = 300
const NOTE = "3 × G36 · 1 × MG3 · 2 × Panzerfaust 3 (4 rounds each)"
const K = SoldierClass.Kind
const ROSTER = [K.RIFLEMAN, K.LMG, K.ROCKET, K.RIFLEMAN, K.ROCKET, K.RIFLEMAN]
const T = CommandLayer.Tool

# made_kinds is stored by role, independently of the spawning order.
func matches(kinds):
    return kinds.size()==6 and kinds.count(K.RIFLEMAN)==3 and kinds.count(K.LMG)==1 and kinds.count(K.ROCKET)==2

func _live_kinds(squad):
    var kinds=[]
    for brain in squad.members:
        if not is_instance_valid(brain):return []
        var soldier=brain.get_parent()
        if not soldier is Soldier or not soldier.cls:return []
        kinds.append(soldier.cls.kind)
    return kinds

func matches_squad(squad,client):
    if squad.has_meta(&"made_kinds"):return matches(squad.get_meta(&"made_kinds"))
    # Live replicas lack made_kinds. Remember a complete, unique loadout
    # so casualties do not change the squad's symbol or its launchers.
    if not client:return false
    if squad.has_meta(&"bw_panzergrenadiere"):return true
    if squad.members.size()!=ROSTER.size():return false
    if not matches(_live_kinds(squad)):return false
    squad.set_meta(&"bw_panzergrenadiere",true)
    return true

# The RTS starting team has no barracks card or made_kinds. Remember its
# complete roster so losing the MG or MANPADS does not restore the RPG.
func _is_start_mg(squad):
    if squad.has_meta(&"bw_start_mg"):return true
    if squad.members.size()!=3:return false
    var kinds=_live_kinds(squad)
    if K.LMG not in kinds or K.ROCKET not in kinds or K.MANPADS not in kinds:return false
    squad.set_meta(&"bw_start_mg",true)
    return true

# Only share the launcher model. The starting team keeps its own map symbol.
func sync_launchers(session,active):
    var uniform=session.uniform
    for squad in session.game.squads:
        if not is_instance_valid(squad) or not session.owns(squad.team):continue
        if not matches_squad(squad,session.wiesel.client()):
            if session.sandbox_mode or not _is_start_mg(squad):continue
        # Squad.members contains the Brain children, not the Soldier bodies.
        for brain in squad.members:
            if not is_instance_valid(brain):continue
            var soldier=brain.get_parent()
            if not soldier is Soldier or soldier.dead or not soldier.cls:continue
            if soldier.cls.kind==K.ROCKET and session.owns(soldier.team):
                uniform._fit_pzf(soldier,active)
    for key in uniform.pzf_slots.keys():
        if not active.has(key):uniform._restore_pzf(key)
    for key in uniform.reserve_slots.keys():
        if not active.has(key):uniform._restore_reserve(key)

# Draw only live Defilade cutouts, using the same Flecktarn pass as the
# other infantry cards. Keep both launcher silhouettes clear of the MG.
func portrait(art,bar):
    var poses=[]
    for tool in [T.RIFLEMAN,T.ROCKET,T.GUNNER]:
        var texture=art.icon(bar._texture_for(tool))
        if not texture:return null
        var image=texture.get_image()
        image.clear_mipmaps()
        poses.append(image.get_region(image.get_used_rect()))
    var canvas=Image.create(512,424,false,Image.FORMAT_RGBA8)
    # Pose, horizontal centre, baseline, height, face left.
    for slot in [[0,250,265,215,false],[0,166,290,201,true],[0,337,290,201,false],
                 [1,100,344,203,true],[1,412,344,203,false],[2,256,389,226,false]]:
        var image=poses[slot[0]].duplicate()
        var width=roundi(float(image.get_width())*slot[3]/image.get_height())
        image.resize(width,slot[3],Image.INTERPOLATE_LANCZOS)
        if slot[4]:image.flip_x()
        canvas.blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i(slot[1]-floori(width*.5),slot[2]-slot[3]))
    canvas.generate_mipmaps()
    return ImageTexture.create_from_image(canvas)

# Mechanized infantry: crossed diagonals and a track inside the unit frame.
# Use an alpha mask so the HUD can supply the actual team colour.
func mark():
    var badge=Image.create(260,192,false,Image.FORMAT_RGBA8)
    for y in range(10,182):
        for x in range(6,254):
            var u=absf(x-129.5)
            var v=absf(y-95.5)
            var track=Vector2(maxf(0,u-46),v).length()
            if u>=111 or v>=73 or absf(track-39)<6 or absf(v-u*0.68)<6:
                badge.set_pixel(x,y,Color.WHITE)
    badge.resize(130,96,Image.INTERPOLATE_LANCZOS)
    badge.fix_alpha_edges()
    badge.generate_mipmaps()
    return ImageTexture.create_from_image(badge)

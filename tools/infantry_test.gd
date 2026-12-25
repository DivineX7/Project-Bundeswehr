extends SceneTree

class Man extends Node3D:
    signal fired(shooter, origin, target, victim)
    var on_gun: Node
    var team := 0
    var dead := false
    var cls := {"kind": 7}
    var _model := Node3D.new()

var men := []
var mod_dir: String
var loads := 0
var base := ImageTexture.new()
class TestAudio extends Node:
    var enabled := true
    var gunfire = preload("res://gunfire_stub.gd").new(null)
class TestGame extends Node:
    var audio := TestAudio.new()
    var command
class Command extends Node:
    var team := 0
    var _rts_sidebar = self
    var _grid = self
class Tile extends Control:
    var tool: int
    var texture
    var _image := TextureRect.new()
var game := TestGame.new()

func get_game(): return game
func load_audio(path): return AudioStreamWAV.load_from_file(mod_dir.path_join(path))

func log_warn(note): push_error(note)
func load_gltf(path):
    loads += 1
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var err := doc.append_from_file(mod_dir.path_join(path), state)
    assert(err == OK)
    return doc.generate_scene(state)

func load_script(file):
    assert(file in ["main.gd", "mg3_audio.gd", "cards.gd"])
    var code := FileAccess.get_file_as_string(mod_dir.path_join(file))
    var script := GDScript.new()
    code = code.replace("res://scripts/fx/gunfire.gd", "res://gunfire_stub.gd")
    code = code.replace("owner: Audio", "owner").replace("from: Soldier,", "from,").replace("Game.Sfx.SHOT", "0")
    code = code.replace("CommandLayer.Tool", "{MEDEVAC=0,SQ_RIFLES=1,SQ_MG=2,SQ_AT=3,SQ_RECON=4,SQ_SAPPERS=5,SQ_MANPADS=6,SQ_MORTARS=7,SQ_SNIPERS=8,SQ_ATGM=9,SQ_SUPPORT=10,SQ_SF=11,RIFLEMAN=12,MARKSMAN=13}")
    code = code.replace("soldier is Soldier", "soldier is Node3D")
    code = code.replace('UnitFigures.texture(Faction.Kind.BLUE,&"rifles")', "null")
    script.source_code = code.replace("SoldierClass.Kind.RIFLEMAN", "7").replace("SoldierClass.Kind.SNIPER", "9")
    script.source_code = script.source_code.replace("MenuMusic.sfx_bus()", '&"Master"')
    script.source_code = script.source_code.replace("SoldierClass.Kind.ROCKET", "5").replace("SoldierClass.Kind.LMG", "10").replace("SoldierClass.Kind.MARKSMAN", "11").replace("SoldierClass.Kind.SPOTTER", "12")
    assert(script.reload() == OK)
    return script

func soldier():
    var s := Man.new()
    root.add_child(s)
    s._model.name = "Swat"
    s.add_child(s._model)
    for part in ["Soldier_head", "Soldier_body", "blue_ac_g0"]:
        var node := MeshInstance3D.new()
        node.name = part
        node.mesh = BoxMesh.new()
        s._model.add_child(node)
        if part == "blue_ac_g0":
            node.material_override = StandardMaterial3D.new()
            node.position = Vector3(.1,.2,.3)
        else:
            var mat := ShaderMaterial.new()
            mat.shader = Shader.new()
            mat.shader.code = "shader_type spatial; uniform sampler2D albedo_tex; uniform sampler2D normal_tex;"
            mat.set_shader_parameter("albedo_tex", base)
            mat.set_shader_parameter("normal_tex", base)
            node.set_surface_override_material(0,mat)
    men.append(s)
    return s

func _initialize(): call_deferred("run")

func check_card_images(unit):
    var fixtures = OS.get_environment("BW_CARD_FIXTURES")
    var preview = Image.create(1050,360,false,Image.FORMAT_RGBA8)
    preview.fill(Color("111111"))
    var roles = ["RIFLEMAN","GUNNER","MARKSMAN","MEDIC","RPG","DRONE OP",
        "MORTAR TEAM","ENGINEER","ATGM TEAM","RECON SQUAD"]
    for i in roles.size():
        var sample = Image.create(32,32,false,Image.FORMAT_RGBA8)
        # Match the warm sand threshold used for the exported WEST textures.
        sample.fill_rect(Rect2i(1,1,30,30),Color("c4ad73"))
        sample.set_pixel(7,7,Color("346abc"))
        if fixtures:
            sample = Image.load_from_file(fixtures.path_join(roles[i]+".png"))
            assert(sample and not sample.is_empty())
        var stock = ImageTexture.create_from_image(sample)
        var icon = unit.card_icon(stock)
        assert(icon and icon!=stock and unit.card_icon(stock)==icon)
        var image = icon.get_image()
        assert(stock.get_image().get_data()==sample.get_data())
        assert(image.get_used_rect()==sample.get_used_rect())
        var sand = 0
        var changed = 0
        for y in range(0,image.get_height(),4):
            for x in range(0,image.get_width(),4):
                var c = sample.get_pixel(x,y)
                var pixel = image.get_pixel(x,y)
                assert(c.a==pixel.a)
                if c.a>.8 and c.r-c.b>.09 and c.r-c.g<.10:
                    sand += 1
                    if pixel.r<c.r*.9 and pixel.g>pixel.b: changed += 1
        assert(sand>20 and changed>.6*sand,roles[i])
        if not fixtures: assert(image.get_pixel(7,7).b<.5)
        image.clear_mipmaps()
        image.resize(208,172,Image.INTERPOLATE_LANCZOS)
        preview.blend_rect(image,Rect2i(0,0,208,172),Vector2i(i%5*210,int(i/5)*180))
    if OS.get_environment("BW_CARD_PREVIEW"):
        assert(preview.save_png(OS.get_environment("BW_CARD_PREVIEW"))==OK)

func run():
    quit(1)
    mod_dir = OS.get_cmdline_user_args()[0].path_join("project_bundeswehr/components/infantry")
    base.resource_path = "res://Assets/New soldier/Swat_0.png"
    var unit = load_script("main.gd").new()
    root.add_child(unit)
    unit.api = self
    check_card_images(unit)
    var cmd := Command.new()
    game.command = cmd
    var tex = Image.create(32,32,false,Image.FORMAT_RGBA8)
    tex.fill(Color("c4a873"))
    var sand = ImageTexture.create_from_image(tex)
    for i in 13:
        var tile := Tile.new()
        tile._image.texture = sand
        tile.texture = sand
        tile.tool = i
        tile.add_child(tile._image)
        cmd.add_child(tile)
    unit._update_cards(cmd)
    assert(unit.pictures.size() == 12 and not cmd.get_child(12)._image.material)
    for i in 12:
        var pic = cmd.get_child(i)._image
        assert(pic.texture!=sand and pic.texture.get_image().get_pixel(7,7).r<.7)
        assert(pic.material.get_shader_parameter("baked"))
        assert(cmd.get_child(i).texture==pic.texture)
        pic.texture = sand
    unit._update_cards(cmd if cmd.team==0 else null)
    for i in 12:
        assert(cmd.get_child(i)._image.texture==unit.card_icon(sand))
        assert(cmd.get_child(i).texture==unit.card_icon(sand))
    assert(cmd.get_child(12)._image.texture==sand)
    var first = cmd.get_child(0)
    assert(first._image.material.get_shader_parameter("pattern") == unit.west_map)
    first.tool = 99
    unit._update_cards(cmd if cmd.team==0 else null)
    assert(not first._image.material and first._image.texture==sand)
    first.tool = 0
    cmd.team = 1
    unit._update_cards(cmd if cmd.team==0 else null)
    assert(unit.pictures.is_empty() and not cmd.get_child(1)._image.material)
    for tile in cmd.get_children():
        assert(tile.texture==sand and tile._image.texture==sand)
    cmd.team = 0
    unit._update_cards(cmd if cmd.team==0 else null)
    assert(first._image.material.shader==unit.card_material.shader)
    unit._mod_unload()
    assert(not first._image.material)
    # The current RTS HUD already has a material before the mod sees the card.
    var hud := ShaderMaterial.new()
    hud.shader = Shader.new()
    hud.shader.code = "shader_type canvas_item; uniform float pick; uniform float lift; uniform vec2 px; uniform float cut;"
    hud.set_shader_parameter("lift", 0.25)
    var second = cmd.get_child(1)._image
    var foreign := CanvasItemMaterial.new()
    first._image.material = hud
    second.material = hud.duplicate()
    cmd.get_child(2)._image.material = foreign
    unit.api = self
    unit._update_cards(cmd if cmd.team==0 else null)
    var painted = first._image.material
    assert(painted != hud and painted != second.material)
    assert(first._image.texture!=sand and painted.get_shader_parameter("baked"))
    assert(cmd.get_child(2)._image.texture==sand)
    assert(painted.get_shader_parameter("hud") and painted.get_shader_parameter("pattern") == unit.west_map)
    assert(painted.get_shader_parameter("lift") == 0.25)
    assert(cmd.get_child(2)._image.material == foreign)
    painted.set_shader_parameter("pick", 1.0)
    unit._update_cards(cmd if cmd.team==0 else null)
    assert(first._image.material == painted and second.material.get_shader_parameter("pick") != 1.0)
    cmd.team = 1
    unit._update_cards(cmd if cmd.team==0 else null)
    assert(first._image.material == hud and hud.get_shader_parameter("pick") == 1.0)
    assert(first._image.texture==sand)
    cmd.team = 0
    unit._update_cards(cmd if cmd.team==0 else null)
    unit._mod_unload()
    assert(first._image.material == hud)
    for i in 3:
        cmd.get_child(i)._image.material = null
    unit.api = self
    # Helmet and belt may sample the same tape texel. Only the head should pass.
    var test_mesh := ArrayMesh.new()
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0,1.75,0), Vector3(0,1,0), Vector3(.35,1.7,0)])
    test_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mask: Image = unit._helmet_mask(test_mesh).get_image()
    assert(mask.get_pixel(0,0).r == 1 and mask.get_pixel(1,0).r == 0 and mask.get_pixel(2,0).r == 0)
    var a = soldier()
    var b = soldier()
    var gun = a._model.get_node("blue_ac_g0")
    var coat = a._model.get_node("Soldier_body")
    var old = [gun.mesh,gun.transform,gun.material_override,coat.get_active_material(0)]
    for s in [a,b]:
        unit._fit(s._model,s.get_instance_id(),false,true)
    assert(unit.rigs.size()==2 and loads==1 and gun.mesh==unit.weapon)
    assert(gun.mesh == b._model.get_node("blue_ac_g0").mesh)
    assert(gun.mesh.get_surface_count()==1 and gun.mesh.surface_get_array_index_len(0)>0)
    assert(gun.get_active_material(0).albedo_texture.get_image().get_format()==Image.FORMAT_DXT1)
    assert(coat.get_active_material(0)!=old[3])
    assert(unit.g36_samples.size()==2)
    assert(unit._infantry_shot(a,Vector3.ZERO))
    assert(unit.rifles[a.get_instance_id()].sequence==1)
    unit._restore(a.get_instance_id())
    assert([gun.mesh,gun.transform,gun.material_override,coat.get_active_material(0)]==old)
    unit._restore(b.get_instance_id())
    var atlas := ImageTexture.new()
    atlas.resource_path = "res://Assets/West/west_mc_atlas.png"
    for i in range(1,7):
        var west = soldier()
        west._model.name = "mc_crew" if i==6 else "mc_%d" % i
        west._model.get_node("Soldier_head").free()
        var body = west._model.get_node("Soldier_body")
        body.name = "Body"
        var material := StandardMaterial3D.new()
        material.albedo_texture = atlas
        body.set_surface_override_material(0,material)
        unit._fit(west._model,west.get_instance_id(),true,true)
        assert(west._model.get_node("blue_ac_g0").mesh == unit.weapon)
        assert(body.get_active_material(0) is ShaderMaterial)
        unit._restore(west.get_instance_id())
        assert(body.get_active_material(0)==material)
    var before = loads
    var sniper = men.back()
    sniper.cls.kind = 9
    assert(unit.g28 == null)
    var rifle := MeshInstance3D.new()
    rifle.name = "sniper"
    rifle.mesh = BoxMesh.new()
    rifle.mesh.resource_path = "res://Assets/Rifles/sniper.glb::mock"
    rifle.material_override = StandardMaterial3D.new()
    rifle.set_surface_override_material(0, StandardMaterial3D.new())
    sniper._model.add_child(rifle)
    var original = [rifle.mesh, rifle.transform, rifle.material_override, rifle.get_surface_override_material(0)]
    unit._fit_sniper(sniper,sniper.get_instance_id())
    var fitted = rifle.transform
    assert(rifle.mesh == unit.g28 and rifle.mesh.surface_get_array_index_len(0) == 81861)
    assert(rifle.get_active_material(0).albedo_texture != null)
    assert((fitted * rifle.get_aabb()).size.z > 1.1)
    assert(rifle.transform == fitted and loads == before + 1)
    unit._restore_sniper(sniper.get_instance_id())
    assert(original == [rifle.mesh, rifle.transform, rifle.material_override, rifle.get_surface_override_material(0)])
    var gunner = men[-2]
    gunner.cls.kind = 10
    var steel := MeshInstance3D.new()
    steel.name = "Gun_steel"
    steel.mesh = BoxMesh.new()
    steel.mesh.resource_path = "res://Assets/models/pkm.glb::steel"
    steel.material_override = StandardMaterial3D.new()
    steel.set_surface_override_material(0, StandardMaterial3D.new())
    gunner._model.add_child(steel)
    var cover := MeshInstance3D.new()
    cover.mesh = BoxMesh.new()
    cover.mesh.resource_path = "res://Assets/models/pkm.glb::cover"
    cover.layers = 5
    gunner._model.add_child(cover)
    var stock = [steel.mesh, steel.transform, steel.material_override, steel.get_surface_override_material(0)]
    gunner.cls.foot_gunner = true
    gunner.cls.heavy_gun = false
    assert(unit.handheld_mg(gunner))
    unit._fit_mg3(gunner,gunner.get_instance_id())
    unit._ensure_audio()
    assert(unit.mg3 != null and steel.mesh == unit.mg3 and cover.layers == 0)
    assert(steel.get_active_material(0).vertex_color_use_as_albedo)
    var state = unit.gunners[gunner.get_instance_id()]
    var mixer = game.audio.gunfire
    var original_mixer = unit.mg3_original
    assert(mixer == unit.mg3_router and unit.mg3_samples.size() == unit.MG3_ORDER.size())
    var at := Vector3(3,2,1)
    game.audio.enabled = false
    assert(mixer.shot(gunner,at,0,0))
    game.audio.enabled = true
    gunner.on_gun = steel
    assert(not mixer.shot(gunner,at,0,0))
    gunner.on_gun = null
    gunner.team = 1
    assert(not mixer.shot(gunner,at,0,0))
    gunner.team = 0
    assert(not mixer.shot(gunner,at,5,0))
    assert(not mixer.shot(null,at,0,0))
    assert(state.voices.is_empty() and mixer.stock_calls == 4)
    for i in 12:
        assert(mixer.shot(gunner,at,0,0))
        gunner.fired.emit(gunner,at,Vector3.ZERO,null)
        assert(mixer.stock_calls == 4)
        assert(state.sequence == (i+1)%unit.mg3_samples.size() and state.voices.size() <= 12)
        assert(state.voices.back().global_position == at)
        assert(state.voices.back().stream == unit.mg3_samples[i%unit.mg3_samples.size()])
        assert(state.voices.back().stream.get_length() > .1)
    unit._restore_mg3(gunner.get_instance_id())
    assert(cover.layers==5 and loads==before+2)
    assert(stock == [steel.mesh,steel.transform,steel.material_override,steel.get_surface_override_material(0)])
    gunner.cls.kind = 5
    var tube := MeshInstance3D.new()
    tube.name = "Launcher"
    tube.mesh = BoxMesh.new()
    tube.mesh.resource_path = "res://Assets/models/rpg7.glb::tube"
    gunner.add_child(tube)
    var head := MeshInstance3D.new()
    head.name = "Rocket"
    head.position.z = .195127
    head.mesh = BoxMesh.new()
    head.mesh.resource_path = "res://Assets/models/rpg7.glb::head"
    head.visible = false
    gunner.add_child(head)
    var originals = [tube.mesh, head.mesh, head.transform]
    var active = {}
    unit._fit_pzf(gunner,active)
    assert(active.size()==2)
    assert(unit.pzf_slots.size() == 2 and not head.visible)
    assert(tube.mesh != originals[0] and head.mesh != originals[1])
    assert(head.transform == originals[2] and absf(head.get_aabb().end.z - .3486) < .001)
    head.show()
    unit.release_unused_launchers({})
    assert([tube.mesh, head.mesh, head.transform] == originals and unit.pzf_slots.is_empty())
    unit._mod_unload()
    assert(unit.pictures.is_empty() and not first._image.material)
    assert(unit.mg3_samples.is_empty() and game.audio.gunfire==original_mixer)
    cmd.free()
    game.audio.free()
    game.free()
    assert(unit.snipers.is_empty() and rifle.mesh == original[0] and unit.g28 == null)
    assert(unit.rigs.is_empty() and unit.skins.is_empty())
    unit.free()
    for s in men:
        if is_instance_valid(s): s.free()
    print("INFANTRY_OK")
    quit(0)

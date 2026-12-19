extends Node

# Use the game's paint mask and rest coordinates so the finish follows the arm.
const FINISH = """
        vec3 p_bw = v_lpos;
        vec3 q_bw = p_bw * vec3(1.7, 2.45, 1.65);
        float field_bw = sin(q_bw.z + q_bw.y + 1.6*sin(q_bw.x + q_bw.y*.83))
            + .68*cos(q_bw.x*1.6 - q_bw.z*1.47 + sin(q_bw.y*2.1))
            + .36*sin(q_bw.y*3.1 + q_bw.z*2.38 + q_bw.x)
            + .13*cos(q_bw.z*6.8 - q_bw.y*4.4 + q_bw.x*5.2);
        vec3 tint_bw = mix(vec3(.069,.092,.046),vec3(.113,.060,.034),smoothstep(.59,.65,field_bw));
        tint_bw = mix(tint_bw,vec3(.013,.016,.015),1.0-smoothstep(-.84,-.78,field_bw));
        if (p_bw.z < -3.0 && p_bw.y < 3.8) tint_bw = vec3(.064,.074,.081);
        alb = mix(alb, tint_bw * clamp(lum / max(paint_lum.x, .001), .0, 1.6), wa);
        // The stock stripe wraps around the engine cover outside the paint mask.
        if (bw_cover) {
            alb = tint_bw * clamp(.97 + .08 * lum, .97, 1.05);
        }
        if (abs(p_bw.x) > 1.65) {
            vec2 xy_bw = abs(p_bw.zy - vec2(1.285,2.045)) / .332;
            float u_bw = max(xy_bw.x,xy_bw.y);
            float w_bw = min(xy_bw.x,xy_bw.y);
            float edge_bw = max(u_bw-1., w_bw-(.19+.23*u_bw*u_bw));
            float aa_bw = clamp(fwidth(edge_bw),.008,.24);
            vec3 ink_bw = mix(vec3(.006),vec3(.84),smoothstep(-.092-aa_bw,-.092+aa_bw,edge_bw));
            alb = mix(alb,ink_bw,1.-smoothstep(-aa_bw,aa_bw,edge_bw));
            vec2 flag_bw = p_bw.zy - vec2(.05,1.995);
            if (p_bw.x < 0. && abs(flag_bw.x)<.177 && abs(flag_bw.y)<.104) {
                alb = flag_bw.y>.034 ? vec3(.005) : (flag_bw.y<-.034 ? vec3(.89,.49,.008) : vec3(.62,.008,.006));
            }
        }
"""
var api
var shaders := {}
var painted := {}
var timer := 0.0

func _mod_init(a):
    api = a

func _finish(mesh, gear):
    var src = mesh.get_active_material(0)
    if not src is ShaderMaterial or not src.shader: return null
    if not shaders.has(src.shader):
        var code = src.shader.code.replace('#include "vehicle_', '#include "res://shaders/vehicle_')
        if gear:
            if not "ALBEDO = alb;" in code: return null
            code = code.replace("ALBEDO = alb;", "ALBEDO = vec3(dot(alb,vec3(.299,.587,.114))) * vec3(.46,.54,.60);")
        else:
            var start = code.find("alb = mix(alb, paint_a.rgb")
            var end = code.find("if (paint_dirt.a",maxi(start,0))
            if start < 0 or end < 0: return null
            code = code.left(start) + FINISH + code.substr(end)
            code = code.replace("if (use_paint) {", """
    bool bw_cover = v_lpos.y > 1.77 && v_lpos.y < 2.34 &&
        (v_lpos.z > 2.55 || (v_lpos.x < -1.60 && v_lpos.z > .42) ||
         (v_lpos.x > 1.60 && v_lpos.z > -.52));
    if (use_paint) {""")
            code = code.replace("ALBEDO = alb;", "if (bw_cover) { m = 0.0; r = 0.82; } ALBEDO = alb;")
            code = code.replace("if (use_albedo_tex && camo_style != 0 && camo_ok)", "if (false)")
        var shader = Shader.new()
        shader.code = code
        shaders[src.shader] = shader
    var mat = ShaderMaterial.new()
    mat.shader = shaders[src.shader]
    for param in src.shader.get_shader_uniform_list():
        var value = src.get_shader_parameter(param.name)
        if value != null: mat.set_shader_parameter(param.name,value)
    return mat

func _attach(v):
    var parts = []
    for path in ["Model/Gear","Model/Sprung/Hull","Model/Sprung/Arm/Mesh"]:
        var m = v.get_node_or_null(path)
        if not m is MeshInstance3D or not m.mesh or m.material_override: return
        var mat = _finish(m,path=="Model/Gear")
        if not mat: return
        parts.append([m,m.get_surface_override_material(0),mat])
    for part in parts: part[0].set_surface_override_material(0,part[2])
    painted[v.get_instance_id()] = parts

func _remove(id):
    for part in painted[id]:
        var m = part[0]
        if is_instance_valid(m) and m.mesh and m.get_surface_override_material(0)==part[2]:
            m.set_surface_override_material(0,part[1])
    painted.erase(id)

func _process(dt):
    timer -= dt
    if timer > 0 or not api: return
    timer = .25
    var live = {}
    if not api.is_online_mp() and api.is_in_match():
        for v in api.get_vehicles():
            if not is_instance_valid(v) or not v is Vehicle or v.kind != Vehicle.Kind.EXCAVATOR or v.dead: continue
            var id = v.get_instance_id()
            live[id] = true
            if not painted.has(id): _attach(v)
    for id in painted.keys():
        if not live.has(id): _remove(id)

func _mod_unload():
    for id in painted.keys(): _remove(id)
    shaders.clear()
    api = null

func _exit_tree():
    _mod_unload()

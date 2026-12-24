extends Node

var api
var template
var rigs := {}
var launcher_script

# Preserve live references, timers and existing orders on the original node.
func _swap(node, script):
    var saved := {}
    var base: Script = GradLauncher
    for prop in base.get_script_property_list():
        if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
            saved[prop.name] = node.get(prop.name)
    node.set_script(script)
    for field in saved:
        if not is_same(node.get(field), saved[field]):
            node.set(field, saved[field])

func _balance(gun):
    if gun.get_script()!=launcher_script.get_base_script(): return
    _swap(gun,launcher_script)
    # Keep partially spent stores and never re-apply the capacity difference
    # to a snapshot received from the host.
    gun.rounds = clampi(gun.rounds,0,gun.full_rounds())
    gun.owed = clampi(gun.owed,0,gun.rounds)

func _pivot(parent, title, offset):
    var pivot := Node3D.new()
    pivot.name = title
    parent.add_child(pivot)
    pivot.position = offset
    return pivot

func _release(id):
    var r = rigs[id]
    if is_instance_valid(r.gun) and r.gun.get_script()==launcher_script:
        _swap(r.gun,launcher_script.get_base_script())
    if is_instance_valid(r.gun) and is_instance_valid(r.gun._muzzle): r.gun._muzzle.transform = r.old_tip
    for m in r.hidden:
        if is_instance_valid(m) and m.layers==0: m.layers = r.hidden[m]
    if is_instance_valid(r.art): r.art.free()
    rigs.erase(id)

func _animate(r,dt):
    var travel = (r.v.global_position-r.prev).dot(-r.v.global_basis.z.normalized())
    r.prev = r.v.global_position
    for axle in r.wheels:
        axle.rotate_x(travel/(.265*r.art.global_basis.y.length()))
    _aim(r,dt)
    for arm in r.arms:
        var a := Vector3(arm.position.x,0,.68)
        var b = r.pitch.transform * Vector3(a.x,.22,1.65)
        arm.position = (a+b)*.5
        arm.basis = Basis.looking_at(b-a,Vector3.RIGHT).scaled_local(Vector3(1,1,a.distance_to(b)))

func _aim(r,_dt):
    # The original Grad controls traverse, elevation, firing and return to rest.
    var gun = r.gun
    r.yaw.rotation.y = gun._yaw - PI
    r.pitch.rotation.x = -gun._elev
    if is_instance_valid(gun._muzzle):
        gun._muzzle.global_transform = r.pitch.global_transform * Transform3D(Basis(Vector3.UP,PI),Vector3(0,.44,3.15))

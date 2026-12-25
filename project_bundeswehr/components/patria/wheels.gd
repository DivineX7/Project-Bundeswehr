extends RefCounted

# Use one wheel mesh for both sides. A half-turn around Y points the hub outwards.
static func batch(hull: Node3D) -> MultiMeshInstance3D:
    var wheels := []
    for side in ["R","L"]:
        for axle in [1,2,3]:
            var n=hull.get_node("Wheel%s%d"%[side,axle])
            wheels.append(n)
    var inst:=MultiMeshInstance3D.new()
    inst.name="WheelSet"
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.mesh=wheels[0].mesh
    mm.instance_count=6
    inst.multimesh=mm
    var locations:=[]
    for n in wheels:
        locations.append(n.position)
        n.free()
    inst.set_meta("locations",locations)
    hull.add_child(inst)
    pose(inst,0,0)
    return inst

static func pose(inst:MultiMeshInstance3D,roll:float,steer:float):
    var locations=inst.get_meta("locations")
    for i in 6:
        var yaw=steer*[1.0,0.5,0.0][i%3]
        var b=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,roll)
        if i>=3:
            b=b*Basis(Vector3.UP,PI)
        inst.multimesh.set_instance_transform(i,Transform3D(b,locations[i]))

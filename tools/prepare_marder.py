"""Rebuild Marder.glb from the unmodified CC BY 4.0 download. Requires NumPy."""
from pathlib import Path
import hashlib
import sys
import json
import struct
import numpy as np

BASE = Path(__file__).resolve().parents[1]
original = Path(sys.argv[1]).read_bytes()
assert hashlib.sha256(original).hexdigest() == "9481e4d9b2f21bd21683102cf9ace45a7f29b8bfbf7feb8d9d49389340d42760"
size = struct.unpack_from("<I", original, 12)[0]
src = json.loads(original[20:20+size])
data = memoryview(original)[28+size:]
blob = bytearray()
credit = src["asset"]["extras"].copy()
credit["changes"] = "Presentation plane and invisible overlays removed. Shared textures, simplified materials, grouped geometry, normalized axes, turret and weapon pivots."
doc = dict(asset=dict(version="2.0", generator="Defilade Marder prototype", extras=credit,
                      copyright="MARDER IFV by lm9241221 (LM3D), CC BY 4.0"),
           scene=0, scenes=[dict(nodes=[0])], nodes=[], meshes=[], materials=[], textures=[],
           images=[], samplers=src["samplers"], bufferViews=[], accessors=[])


def block(raw, target=None):
    blob.extend(bytes(-len(blob) % 4))
    view = dict(buffer=0, byteLength=len(raw), byteOffset=len(blob))
    if target:
        view["target"] = target
    blob.extend(raw)
    doc["bufferViews"].append(view)
    return len(doc["bufferViews"]) - 1


def attribute(key):
    a = src["accessors"][key]
    v = src["bufferViews"][a["bufferView"]]
    width = {"SCALAR": 1, "VEC3": 3, "VEC2": 2}[a["type"]]
    assert v.get("byteStride", 4*width) == 4*width
    return np.frombuffer(data, dtype={5125: "<u4", 5126: "<f4"}[a["componentType"]],
                         count=a["count"] * width, offset=v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)


def write_array(values, kind):
    index = kind == "SCALAR"
    array = np.concatenate(values)
    assert np.isfinite(array).all()
    if index:
        assert array.min() >= 0 and array.max() < 65535
    array = array.astype("<u2" if index else "<f4")
    a = dict(bufferView=block(array.tobytes(), 34963 if index else 34962), componentType=5123 if index else 5126,
             type=kind, count=len(array))
    if kind == "VEC3":
        a.update(min=array.min(0).tolist(), max=array.max(0).tolist())
    doc["accessors"].append(a)
    return len(doc["accessors"]) - 1


def texture_bytes(i):
    view = src["bufferViews"][src["images"][src["textures"][i]["source"]]["bufferView"]]
    pos = view["byteOffset"]
    return data[pos:pos+view["byteLength"]]


# Reuse the embedded JPEG bytes exactly. The source's grayscale roughness map
# doubles as a metallic map. Constant matte paint avoids excessive specular glare.
for i, name, rough, metal in [(1,"Tarnlack",0.79,0.12),(30,"Ketten",0.88,0.22)]:
    tex = len(doc["textures"])
    doc["images"].append(dict(name=name, bufferView=block(texture_bytes(i)), mimeType="image/jpeg"))
    doc["textures"].append(dict(source=tex, sampler=0))
    doc["materials"].append(dict(name=name, doubleSided=True, pbrMetallicRoughness=dict(
        baseColorTexture=dict(index=tex), roughnessFactor=rough, metallicFactor=metal)))
doc["materials"].append(src["materials"][src["meshes"][39]["primitives"][0]["material"]])
doc["materials"][2]["name"] = "Halterung"

# Original coordinates are Z-up with the barrel facing -Y. Rotate to Y-up, -Z forward.
def axes(xyz):
    return np.asarray(xyz, dtype=np.float64)[..., [0,2,1]] * [-1,1,1]


scale = src["nodes"][0]["matrix"][0]
origin = np.array([85932.5, 83321.5, 0.0])
pivots = []
included = set()


def part(name, parent, pivot, sections=()):
    index = len(doc["nodes"])
    node = dict(name=name)
    if parent is not None:
        doc["nodes"][parent].setdefault("children", []).append(index)
        node["translation"] = (axes(np.asarray(pivot)-pivots[parent])*scale).tolist()
    pivots.append(np.array(pivot))
    doc["nodes"].append(node)
    if not sections:
        return index
    node["mesh"] = len(doc["meshes"])
    mesh = dict(name=name, primitives=[])
    doc["meshes"].append(mesh)
    for mat, parts in sections:
        xyz, normals, uv, indices = [], [], [], []
        count = 0
        for i in parts:
            assert i not in included
            included.add(i)
            p = src["meshes"][i]["primitives"][0]
            m = src["materials"][p["material"]]["pbrMetallicRoughness"]
            if mat != 2:
                assert texture_bytes(m["baseColorTexture"]["index"]) == texture_bytes([1,30][mat])
            attr = p["attributes"]
            pos = attribute(attr["POSITION"])
            norm = axes(attribute(attr["NORMAL"]))
            norm /= np.linalg.norm(norm,axis=1,keepdims=True).clip(min=1e-8)
            xyz.append(axes(pos-pivots[index])*scale)
            normals.append(norm)
            if mat != 2:
                uv.append(attribute(attr["TEXCOORD_0"]))
            ind = attribute(p["indices"])
            assert ind.max() < len(pos)
            indices.append(ind + count)
            count += len(pos)
        attrs = dict(POSITION=write_array(xyz,"VEC3"), NORMAL=write_array(normals,"VEC3"))
        if uv:
            attrs["TEXCOORD_0"] = write_array(uv,"VEC2")
        mesh["primitives"].append(dict(attributes=attrs, material=mat, indices=write_array(indices,"SCALAR")))
    return index


root = part("Marder", None, origin)
hull = part("Hull",root,origin,[(0,[6,7,10,*range(20,36),56,57])])
part("Ramp", hull, origin + axes([0,0.445,2.95])/scale, [(0,[9])])
for side, track, rollers in [
    ("L", 36, [44,40,43,42,41,46,45,47,15,14,16]),
    ("R", 37, [50,52,53,54,51,48,55,49,17,19,18])
]:
    part("Track"+side, hull, origin, [(1,[track])])
    for number, mesh_idx in enumerate(rollers):
        primitive = src["meshes"][mesh_idx]["primitives"][0]
        pos = attribute(primitive["attributes"]["POSITION"])
        pivot = (pos.min(0).astype(float)+pos.max(0))/2
        part("Wheel"+side+str(number), hull, pivot, [(0,[mesh_idx])])
credit["changes"] += " Split wheels, tracks and rear ramp with local pivots."
turret = part("Turret",hull,[83989,84185,38994],[(0,[8,38]),(2,[39])])
gun = part("Gun",turret,[83536,85300,51619],[(0,[3,12,13])])
part("Muzzle",gun,[83536,51121,51619])
milan = part("MILAN",turret,[70598,80381,53814],[(0,[4,5,11])])
part("MILAN_Exit",milan,[70247,68473,56756])
assert included == set(range(3,58))
faces = sum(a["count"]//3 for a in doc["accessors"] if a["type"]=="SCALAR")
assert faces == 19045
doc["buffers"] = [dict(byteLength=len(blob))]
blob.extend(bytes(-len(blob)%4))
meta = json.dumps(doc, separators=(",",":")).encode()
meta += b" " * (-len(meta)%4)
glb = struct.pack("<4sIII4s",b"glTF",2,28+len(meta)+len(blob),len(meta),b"JSON") + meta
glb += struct.pack("<I4s", len(blob), b"BIN\0") + blob
(BASE/"project_bundeswehr/components/marder/Marder.glb").write_bytes(glb)
print(f"{faces} triangles, {len(glb)} bytes, {len(doc['meshes'])} meshes")

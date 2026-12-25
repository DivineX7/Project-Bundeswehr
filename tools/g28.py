"""Pack the supplied Sketchfab HK G28 into a single textured surface (numpy, Pillow)."""
import io, json, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image

raw = Path(sys.argv[1]).read_bytes()
size = struct.unpack_from("<I", raw, 12)[0]
src = json.loads(raw[20:20+size])
data = memoryview(raw)[28+size:]
def view(i):
    v = src["bufferViews"][i]
    start = v.get("byteOffset", 0)
    return data[start:start+v["byteLength"]]

def read(i):
    a = src["accessors"][i]
    return np.frombuffer(view(a["bufferView"]), "<f4" if a["componentType"] == 5126 else "<u4",
                         offset=a.get("byteOffset", 0), count=a["count"] * {"VEC3":3,"VEC2":2,"SCALAR":1}[a["type"]]).reshape(a["count"], -1)

atlas = Image.new("RGB", (1536,1024))
regions = [(0,0,1024),(1024,0,512),(1024,512,448),(1472,512,64),(1472,576,64)]
for im,(x,y,w) in zip(src["images"],regions):
    atlas.paste(Image.open(io.BytesIO(view(im["bufferView"]))).convert("RGB").resize((w,w),Image.Resampling.LANCZOS),(x,y))
rows, faces = [], []
offset = 0
for node in src["nodes"]:
    if "mesh" not in node:
        continue
    parent = next(n for n in src["nodes"] if src["nodes"].index(node) in n.get("children",[]))
    transform = np.array(parent["matrix"]).reshape(4,4)
    p = src["meshes"][node["mesh"]]["primitives"][0]
    a = p["attributes"]
    pos = read(a["POSITION"]) @ transform[:3,:3] + transform[3,:3]
    normal = read(a["NORMAL"]) @ transform[:3,:3]
    t = src["materials"][p["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
    x,y,w = regions[t]
    uv = (read(a["TEXCOORD_0"])*w+[x,y])/[1536,1024]
    rows.append(np.column_stack((pos,normal,uv)))
    faces.append(read(p["indices"])+offset)
    offset += len(pos)
vertices, remap = np.unique(np.vstack(rows).astype("<f4"),axis=0,return_inverse=True)
indices = remap.ravel()[np.vstack(faces)].astype("<u4")
assert indices.size == 81861
print(len(vertices), vertices[:,:3].min(0),vertices[:,:3].max(0))
doc = dict(asset=src["asset"],scene=0,scenes=[dict(nodes=[0])],nodes=[dict(mesh=0,name="G28")],
           meshes=[dict(primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,TEXCOORD_0=2),indices=3,material=0)])],
           materials=[dict(pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicFactor=0,roughnessFactor=.78))],
           textures=[dict(source=0)],images=[dict(bufferView=4,mimeType="image/png")],accessors=[],bufferViews=[])
doc["asset"]["generator"]="Bundeswehr Infantry G28 atlas"
blob = bytearray()
def add(b):
    doc["bufferViews"].append(dict(buffer=0,byteOffset=len(blob),byteLength=len(b)))
    blob.extend(b)
    blob.extend(bytes(-len(blob)%4))
for i,arr in enumerate([vertices[:,:3],vertices[:,3:6],vertices[:,6:],indices]):
    add(arr.tobytes())
    doc["accessors"].append(dict(bufferView=i,componentType=5125 if i==3 else 5126,count=len(arr),
        type=["VEC3","VEC3","VEC2","SCALAR"][i],min=arr.min(0).tolist(),max=arr.max(0).tolist()))
png = io.BytesIO()
atlas.save(png,format="PNG")
add(png.getvalue())
doc["buffers"]=[dict(byteLength=len(blob))]
header=json.dumps(doc).encode()
header+=b" "*(-len(header)%4)
out=Path(__file__).resolve().parents[1]/"project_bundeswehr/components/infantry"/"G28.glb"
out.write_bytes(struct.pack("<4sIII4s",b"glTF",2,28+len(header)+len(blob),len(header),b"JSON")+header+struct.pack("<I4s",len(blob),b"BIN\0")+blob)

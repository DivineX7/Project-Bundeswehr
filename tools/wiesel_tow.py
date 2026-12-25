"""Separate connected parts in the supplied Wiesel TOW mesh without changing its textures."""
import json, struct, sys
from pathlib import Path
from collections import defaultdict
raw = Path(sys.argv[1]).read_bytes()
length, = struct.unpack_from("<I",raw,12)
doc=json.loads(raw[20:20+length])
buf=bytearray(raw[28+length:])
def read(i,fmt):
    a=doc['accessors'][i]
    b=doc['bufferViews'][a['bufferView']]
    off=b.get('byteOffset',0)+a.get('byteOffset',0)
    return list(struct.iter_unpack(fmt,buf[off:off+a['count']*struct.calcsize(fmt)//(3 if fmt=='<III' else 1)]))
verts=read(10,"<fff")
faces=read(14,"<III")
links={}
def root(v):
    while v in links:
        v=links[v]
    return v
for face in faces:
    v=root(verts[face[0]])
    for idx in face[1:]:
        w=root(verts[idx])
        if w!=v:links[w]=v
groups=defaultdict(list)
for face in faces:groups[root(verts[face[0]])].append(face)

# Connected shells, in the order of the supplied Sketchfab export.
if len(groups)!=538 or len(verts)!=26751:
    raise ValueError("Expected the original Wiesel TOW (WARNO) GLB")
parts=defaultdict(list)
wheels=[391,393,396,398,401,403,520,523,526,529,532,535]
for k,part in enumerate(groups.values()):
    name="body"
    if 405<=k<=423:
        name="pedestal"
    elif 424<=k<=478:
        name="launcher"
    elif 391<=k<=404 or k>=520:
        name="wheel_"+str(max(i for i in wheels if i<=k))
    parts[name].extend(part)

def append(data,fmt,typ):
    buf.extend(bytes(-len(buf)%4))
    view=dict(buffer=0,byteOffset=len(buf),byteLength=struct.calcsize(fmt)*len(data))
    a=dict(bufferView=len(doc["bufferViews"]),count=len(data),type=typ,
           componentType=5125 if typ=="SCALAR" else 5126)
    if fmt=="<fff":
        a.update(min=list(map(min,zip(*data))),max=list(map(max,zip(*data))))
    doc["bufferViews"].append(view)
    doc["accessors"].append(a)
    for values in data:
        buf.extend(struct.pack(fmt,*values))
    return len(doc["accessors"])-1

orig=doc["meshes"].pop()["primitives"][0]
doc["nodes"].pop()
doc["nodes"][1]["children"].pop()
attrs={}
for key,idx in orig["attributes"].items():
    typ=doc["accessors"][idx]["type"]
    fmt="<"+"f"*int(typ[-1])
    attrs[key]=read(idx,fmt),fmt,typ
for name,triangles in parts.items():
    remap={}
    indices=[(remap.setdefault(v,len(remap)),) for face in triangles for v in face]
    prim=dict(material=orig["material"],indices=append(indices,"<I","SCALAR"),attributes={})
    for key,(data,fmt,typ) in attrs.items():
        prim["attributes"][key]=append([data[v] for v in remap],fmt,typ)
    doc["nodes"][1]["children"].append(len(doc["nodes"]))
    doc["nodes"].append(dict(name=name,mesh=len(doc["meshes"])))
    doc["meshes"].append(dict(name=name,primitives=[prim]))
doc["buffers"][0]["byteLength"]=len(buf)
meta=json.dumps(doc,separators=(",",":")).encode()
meta+=b" "*(-len(meta)%4)
out=struct.pack("<4sIII4s",b"glTF",2,28+len(meta)+len(buf),len(meta),b"JSON")
Path(sys.argv[2]).write_bytes(out+meta+struct.pack("<I4s",len(buf),b"BIN\x00")+buf)

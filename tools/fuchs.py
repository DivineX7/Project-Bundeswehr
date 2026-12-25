"""Prepare the 42manako TPz Fuchs GLB with local pivots. Requires NumPy."""
import json, struct, sys
from pathlib import Path
import numpy as np

raw = Path(sys.argv[1]).read_bytes()
end = 20 + struct.unpack_from('<I', raw, 12)[0]
g = json.loads(raw[20:end])
assert '81658d958dd941bf9d03ad7394933afe' in g['asset']['extras']['source']
g['asset']['extras']['changes'] = 'Godot axes, centered hull, articulated doors and wheels, unarmed roof'
data = bytearray(raw[end+8:])
old = g['nodes']
nodes = []
def node(name, pos, parent=None, mesh=None):
    idx = len(nodes)
    nodes.append(dict(name=name, translation=list(pos)))
    if parent is not None:
        nodes[parent].setdefault('children', []).append(idx)
    if mesh is not None:
        nodes[idx]['mesh'] = mesh
    return idx

def xyz(x,y,z):
    return np.array([-y-.176,z-.008,.172-x])

def field(i):
    a = g['accessors'][i]
    v = g['bufferViews'][a['bufferView']]
    k = int(a['type'][-1])
    return np.ndarray((a['count'],k), '<f4', data,
                      v.get('byteOffset',0)+a.get('byteOffset',0),
                      (v.get('byteStride',k*4),4))

zero = np.zeros(3)
root = node('FuchsBody',zero)
used = set()
def build(i,parent,pivot):
    n = old[i]
    name = n['name']
    # Keep the roof hatch under the original weapon ring.
    if name == 'mount':
        build(61,parent,pivot)
        return
    if i in (27,31):
        pivot = xyz(-3.23,.685 if i==27 else -.86,1.15)
        parent = node('DoorL' if i==27 else 'DoorR',pivot,root)
    elif name.startswith('wheel') and 'mesh' not in n:
        tire = old[old[n['children'][1]]['children'][0]]['mesh']
        a = g['accessors'][g['meshes'][tire]['primitives'][0]['attributes']['POSITION']]
        pivot = xyz(*np.mean([a['min'],a['max']],axis=0))
        num = name[5:] or '1'
        parent = node('Roll'+num,zero,node('Axle'+num,pivot,root))
    if 'mesh' in n:
        node('Part'+str(i),zero,parent,n['mesh'])
        for p in g['meshes'][n['mesh']]['primitives']:
            for key in ('POSITION','NORMAL','TANGENT'):
                if key not in p['attributes']: continue
                j = p['attributes'][key]
                assert j not in used
                used.add(j)
                arr = field(j)
                arr[:,:3] = arr[:,[1,2,0]] * [-1,1,-1]
                if key=='POSITION':
                    arr[:,:3] += xyz(0,0,0)-pivot
                a = g['accessors'][j]
                if 'min' in a:
                    a.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
    for child in n.get('children',[]):
        build(child,parent,pivot)

build(3,root,zero)
meshes = []
for item in nodes:
    if 'mesh' in item:
        meshes.append(g['meshes'][item['mesh']])
        item['mesh'] = len(meshes)-1
g['meshes'] = meshes
g['nodes'] = nodes
g['scenes'] = [dict(nodes=[root])]
header = json.dumps(g,separators=(',',':')).encode()
header += b' '*(-len(header)%4)
out = struct.pack('<4sIII4s',b'glTF',2,28+len(header)+len(data),len(header),b'JSON')
out += header + struct.pack('<I4s',len(data),b'BIN\0') + data
(Path(__file__).resolve().parents[1]/'project_bundeswehr/components/fuchs'/'Fuchs.glb').write_bytes(out)

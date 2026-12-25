import numpy as np,json,struct,sys
from pathlib import Path
src=Path(sys.argv[1]).read_bytes()
n=struct.unpack_from('<I',src,12)[0]
g=json.loads(src[20:20+n])
buf=src[28+n:]
def read(i):
 a=g['accessors'][i]; v=g['bufferViews'][a['bufferView']]
 return np.frombuffer(buf,{5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']],a['count']*dict(SCALAR=1,VEC3=3,VEC2=2,VEC4=4)[a['type']],v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],-1)
out=bytearray()
views=[]; acc=[]; meshes=[]; nodes=[]
def blob(data):
 out.extend(bytes(-len(out)%4))
 views.append(dict(buffer=0,byteOffset=len(out),byteLength=len(data)))
 out.extend(data)
 return len(views)-1
def add(data):
 a=dict(bufferView=blob(data.tobytes()),componentType=5126 if data.dtype.kind=='f' else 5123,count=len(data),type={1:'SCALAR',2:'VEC2',3:'VEC3'}[data.shape[1]])
 if data.shape[1]==3:
  a.update(min=data.min(0).tolist(),max=data.max(0).tolist())
 acc.append(a)
 return len(acc)-1
for image in g['images']:
 v=g['bufferViews'][image['bufferView']]
 o=v.get('byteOffset',0)
 image['bufferView']=blob(buf[o:o+v['byteLength']])
scale=.046
origin=np.array([0,-13.303,211.44])
groups={}
for j,m in enumerate(g['meshes']):
 a=m['primitives'][0]; attrs={k:read(i) for k,i in a['attributes'].items()}
 p=attrs['POSITION']; t=read(a['indices']).reshape(-1,3)
 # Only the two wheel materials contain tires and hubs.
 labels=np.zeros(len(t),int)
 if j in (0,3):
  assert np.all(np.ptp(p[t],axis=1)[:,0]<30)
  c=p[t].mean(1)
  labels=1+(c[:,0]>200)*2+(c[:,1]>0)
 for k in np.unique(labels):
  ix,idx=np.unique(t[labels==k],return_inverse=True)
  groups.setdefault(int(k),[]).append((a['material'],{key:v[ix] for key,v in attrs.items()},idx.reshape(-1,1)))
for k in sorted(groups):
 name=['Body','FrontLeft','FrontRight','RearLeft','RearRight'][k]
 prim=[]
 for material,attrs,idx in groups[k]:
  p=attrs['POSITION'][:,[1,2,0]]
  center=(p.min(0)+p.max(0))*.5 if k else origin
  if k>=3: center[0]= -21.03 if k==3 else 20.5452
  pos=(center-origin)*scale
  if k: pos[1]=13.303*scale
  attrs['POSITION']=((p-center)*scale).astype('<f4')
  attrs['NORMAL']=attrs['NORMAL'][:,[1,2,0]]
  assert idx.max()<65536
  prim.append(dict(attributes={key:add(v) for key,v in attrs.items()},indices=add(idx.astype('<u2')),material=material))
  print(name,len(idx)//3,pos)
 nodes.append(dict(name=name,mesh=k,translation=pos.tolist()))
 meshes.append(dict(name=name,primitives=prim))
out.extend(bytes(-len(out)%4))
g.update(nodes=nodes,meshes=meshes,scenes=[dict(nodes=list(range(5)))],scene=0,buffers=[dict(byteLength=len(out))],accessors=acc,bufferViews=views)
s=json.dumps(g,separators=(',',':')).encode()
s+=b' '*(-len(s)%4)
(Path(__file__).resolve().parents[1]/'project_bundeswehr/components/zetros/Zetros.glb').write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(out)+len(s),len(s),b'JSON')+s+struct.pack('<I4s',len(out),b'BIN\0')+out)

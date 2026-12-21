// Node.js 22+ (node:zlib.crc32)
// npm install --prefix Spieltest/marder-tools --no-save meshoptimizer@0.25.0
// node werkzeug/marder_models.cjs
const fs = require('node:fs');
const path = require('node:path');
const {MeshoptSimplifier: opt} = require('../Spieltest/marder-tools/node_modules/meshoptimizer');
const root = path.join(__dirname,'../bw_fraktion/components/marder_test');
const buf = fs.readFileSync(path.join(root,'Marder.glb'));
const end = 20 + buf.readUInt32LE(12);
const src = JSON.parse(buf.subarray(20,end));
function read(i) {
  const a=src.accessors[i], v=src.bufferViews[a.bufferView];
  const Type = {5123:Uint16Array,5125:Uint32Array,5126:Float32Array}[a.componentType];
  return new Type(buf.buffer,buf.byteOffset+end+8+(v.byteOffset||0)+(a.byteOffset||0),a.count*({SCALAR:1,VEC2:2,VEC3:3}[a.type]));
}
function simplify(node,level) {
  const p=src.meshes[node.mesh].primitives[0], attr=p.attributes;
  const pos=read(attr.POSITION), uv=read(attr.TEXCOORD_0), normals=read(attr.NORMAL);
  const idx=Uint32Array.from(read(p.indices));
  const ratio=level===1 ? .46 : node.name.startsWith("Wheel") ? .25 : .20;
  const target=3*Math.max(12,Math.round(idx.length/3*ratio));
  const attrs=new Float32Array(pos.length/3*5), locked=new Uint8Array(pos.length/3);
  for(let i=0;i<locked.length;i++){
    attrs.set([uv[i*2],uv[i*2+1],...normals.subarray(i*3,i*3+3)],i*5);
  }
  // Protect broad armour panels and track outlines from UV seam collapse.
  for(let i=0;i<idx.length;i+=3){
    const tri=idx.subarray(i,i+3);
    if(tri.some((v,j)=>Math.hypot(...[0,1,2].map(a=>pos[v*3+a]-pos[tri[(j+1)%3]*3+a]))>(node.name==="Hull" ? 1.15 : 1.3))){
      for(const v of tri)locked[v]=1;
    }
  }
  if(node.name==='Hull'){
    for(let i=0;i<locked.length;i++){
      if(Math.abs(pos[3*i])>1.68 && pos[3*i+1]<1.4)locked[i]=1;
    }
  }
  const [indices]=opt.simplifyWithAttributes(idx,pos,3,attrs,5,[.08,.08,.08,.08,.08],locked,target,node.name.startsWith("Wheel") ? .10 : .25,['Permissive']);
  const [remap,count]=opt.compactMesh(indices);
  function pack(arr,width){
    const out=new Float32Array(count*width);
    remap.forEach((v,i)=>{if(v<count)out.set(arr.subarray(i*width,(i+1)*width),v*width)});
    return out;
  }
  return {pos:pack(pos,3),norm:pack(normals,3),uv:pack(uv,2),indices};
}
// Tileable multi-scale soot, oxidised patches and exposed steel flecks.
function scorch(){
  const {deflateSync,crc32}=require('node:zlib');
  const N=512;
  const pixels=Buffer.alloc(N*(N*3+1));
  let seed=942;
  const random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
  function layer(size){
    const grid=Float32Array.from({length:size*size},random);
    const get=(x,y)=>grid[(x%size)+(y%size)*size];
    return (x,y)=>{
      const u=x*size/N,v=y*size/N,i=Math.floor(u),j=Math.floor(v);
      return (get(i,j)*(1-u+i)+get(i+1,j)*(u-i))*(1-v+j)
        +(get(i,j+1)*(1-u+i)+get(i+1,j+1)*(u-i))*(v-j);
    };
  }
  const layers=[4,8,16,32,64,128,256].map(layer);
  for(let y=0;y<N;y++){
    for(let x=0;x<N;x++){
      const n=layers.reduce((v,f,i)=>v+(f(x,y)-.5)*Math.pow(.78,i),0);
      const ash=Math.min(1,Math.max(0,.5+n));
      const value=43+170*ash+40*random();
      const oxide=45*Math.max(0,1-Math.abs(n-.19)*7);
      const start=y*(N*3+1)+1+x*3;
      pixels[start]=Math.min(255,value+oxide);
      pixels[start+1]=value-oxide*.42;
      pixels[start+2]=value-oxide*.84;
    }
  }
  function word(v){const b=Buffer.alloc(4);b.writeUInt32BE(v);return b}
  function chunk(name,data){
    const body=Buffer.concat([Buffer.from(name),data]);
    return Buffer.concat([word(data.length),body,word(crc32(body))]);
  }
  const hdr=Buffer.concat([word(N),word(N),Buffer.from([8,2,0,0,0])]);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',hdr),chunk('IDAT',deflateSync(pixels)),chunk('IEND',Buffer.alloc(0))]);
}
function write(name,nodes,parts,wreck=false){
  const asset=structuredClone(src.asset);
  asset.extras.changes+=' '+name+': simplified geometry'+(wreck?', impact deformation and burnt finish.':', materials supplied by the game.');
  const g={asset,scene:0,scenes:[{nodes:[0]}],nodes,meshes:[],accessors:[],bufferViews:[],buffers:[]};
  const chunks=[];
  let length=0,faces=0;
  function add(data,width,bounds=false){
    const view=g.bufferViews.push({buffer:0,byteOffset:length,byteLength:data.byteLength})-1;
    if(width>1)g.bufferViews[view].byteStride=4*width;
    const a={bufferView:view,count:data.length/width,type:['','SCALAR','VEC2','VEC3'][width],componentType:width===1?5125:5126};
    if(bounds){
      const axes=[0,1,2].map(j=>data.filter((_,i)=>i%3===j));
      a.min=axes.map(x=>Math.min(...x));a.max=axes.map(x=>Math.max(...x));
    }
    length+=data.byteLength;
    chunks.push(Buffer.from(data.buffer,data.byteOffset,data.byteLength));
    return g.accessors.push(a)-1;
  }
  if(wreck) g.materials=[{name:'Oxidised steel',doubleSided:true,pbrMetallicRoughness:{metallicFactor:.18,roughnessFactor:.94}}];
  for(const n of nodes){
    if(n.mesh===undefined)continue;
    const {pos,norm,uv,indices,color}=parts[n.mesh];
    const attributes={POSITION:add(pos,3,true),NORMAL:add(norm,3)};
    if(uv)attributes.TEXCOORD_0=add(uv,2);
    if(color)attributes.COLOR_0=add(color,3);
    const p={attributes,indices:add(indices,1)};
    if(wreck)p.material=0;
    faces+=indices.length/3;
    const primitives=[p];
    if(!wreck && n.name==='Turret'){
      const bracket=src.meshes[n.mesh].primitives[1];
      primitives.push({attributes:{POSITION:add(read(bracket.attributes.POSITION),3,true),NORMAL:add(read(bracket.attributes.NORMAL),3)},indices:add(Uint32Array.from(read(bracket.indices)),1)});
      faces+=read(bracket.indices).length/3;
    }
    n.mesh=g.meshes.push({name:n.name,primitives})-1;
  }
  if(wreck){
    const png=scorch();
    g.images=[{mimeType:'image/png',bufferView:g.bufferViews.length}];
    g.bufferViews.push({buffer:0,byteOffset:length,byteLength:png.length});
    g.textures=[{source:0}];
    g.materials[0].pbrMetallicRoughness.baseColorTexture={index:0};
    const pad=Buffer.alloc((4-png.length%4)%4);
    chunks.push(png,pad);
    length+=png.length+pad.length;
  }
  g.buffers.push({byteLength:length});
  const json=Buffer.from(JSON.stringify(g));
  const padded=Buffer.concat([json,Buffer.alloc((4-json.length%4)%4,32)]);
  const header=(...words)=>Buffer.from(new Uint32Array(words).buffer);
  fs.writeFileSync(path.join(root,name+'.glb'),Buffer.concat([header(0x46546c67,2,28+padded.length+length,padded.length,0x4e4f534a),padded,header(length,0x004e4942),...chunks]));
  console.log(name,faces);
}

// Collapse the running gear and twist the upper assembly around its own
// mounting ring. Weld coincident vertices through the same deformation.
function wreck(parts){
  const pos=[],norm=[],uv=[],color=[],indices=[];
  const {sin,cos,exp,max,min}=Math;
  function turn(x,y,a){return [x*cos(a)-y*sin(a),x*sin(a)+y*cos(a)]}
  const ring=src.nodes.find(n=>n.name==='Turret').translation;
  for(const node of src.nodes){
    if(node.mesh===undefined || node.name==='MILAN')continue;
    const m=parts[node.mesh], start=pos.length/3;
    const upper=['Gun','Turret'].includes(node.name);
    const gun=node.name==='Gun';
    const gear=/Track|Wheel/.test(node.name);
    const [dx,dy,dz]=upper&&!gun?[0,0,0]:node.translation;
    for(let i=0;i<m.pos.length;i+=3){
      let [x,y,z]=m.pos.subarray(i,i+3);
      let [nx,ny,nz]=m.norm.subarray(i,i+3);
      if(gun){[y,z]=turn(y,z,-.42);[ny,nz]=turn(ny,nz,-.42)}
      x+=dx;y+=dy;z+=dz;
      if(upper){
        [x,y]=turn(x,y,-.29);[nx,ny]=turn(nx,ny,-.29);
        [x,z]=turn(x,z,1.06);[nx,nz]=turn(nx,nz,1.06);
        x+=ring[0]+.22;y+=ring[1]-.12;z+=ring[2]-.16;
      }
      const hit=exp(-((x-1.42)**2+(z+1.18)**2)*1.45);
      const noise=sin(x*14+z*11)*sin(z*17-y*10);
      x+=hit*(.13*noise-.24);
      y=max(.01,y*(.89-.038*x)-.09+hit*(.12*noise-.22));
      if(gear && x>0 && z<-.6){x+=.18*hit;y=max(.01,y-.16*hit)}
      pos.push(x,y,z);
      uv.push((z+.57*x)/3,(y+.73*x-.2*z)/3);
      norm.push(nx,ny,nz);
      const rust=max(0,min(1,.32+.33*sin(z*3+y*4)+.24*noise+.22*cos(x*8-y*2)));
      const ash=.37*(.68+.21*noise+.18*sin(x*6+z*5))*(1-.83*hit)*(gear ? .52 : 1);
      color.push(ash*(.045+.135*rust),ash*(.044+.031*rust),ash*(.04-.009*rust));
    }
    for(const j of m.indices)indices.push(start+j);
  }
  write('Marder-Wreck',[{name:'BurntHull',mesh:0}],[{pos:new Float32Array(pos),uv:new Float32Array(uv),norm:new Float32Array(norm),indices:new Uint32Array(indices),color:new Float32Array(color)}],true);
}
opt.ready.then(()=>{
  for(const level of [1,2]){
    const parts=[];
    for(const n of src.nodes)if(n.mesh!==undefined)parts[n.mesh]=simplify(n,level);
    write('Marder-LOD'+level,structuredClone(src.nodes),parts);
    if(level===2){
      const gun=src.nodes.find(n=>n.name==='Gun');
      parts[gun.mesh]=simplify(gun,1);
      wreck(parts);
    }
  }
});

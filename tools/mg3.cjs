const fs = require('node:fs');
const path = require('node:path');
// GoldbergR, MG 3 (Low-Poly). Preserve attribution in asset.extras.
const source = fs.readFileSync(process.argv[2]);
const length = source.readUInt32LE(12);
const doc = JSON.parse(source.toString('utf8', 20, 20+length));
const bin = source.subarray(28+length);
function read(id) {
    const a = doc.accessors[id], view = doc.bufferViews[a.bufferView];
    const Type = a.componentType === 5126 ? Float32Array : Uint32Array;
    return new Type(bin.buffer, bin.byteOffset+(view.byteOffset||0)+(a.byteOffset||0),
        a.count*(a.type === 'VEC3' ? 3 : 1));
}
const xyz=[], normals=[], colors=[], indices=[], unique=new Map();
for (const mesh of doc.meshes) {
    for (const p of mesh.primitives) {
        if (p.mode === 1) continue; // Two loose lines, no surface.
        const base = doc.materials[p.material].pbrMetallicRoughness.baseColorFactor;
        // Dark blued steel, preserving the original brass and belt colors.
        const color = p.material < 4 ? base : [base[0]*.15,base[1]*.19,base[2]*.23,1];
        const pos = read(p.attributes.POSITION), normal = read(p.attributes.NORMAL);
        for (const i of read(p.indices)) {
            const j=i*3;
            const v=[pos[j],pos[j+2],-pos[j+1]];
            const n=[normal[j],normal[j+2],-normal[j+1]];
            const key=[...v,...n,p.material].join(',');
            if (!unique.has(key)) {
                unique.set(key,xyz.length/3);
                xyz.push(...v);
                normals.push(...n);
                colors.push(...color);
            }
            indices.push(unique.get(key));
        }
    }
}
const out={asset:{...doc.asset,generator:'Bundeswehr Infantry MG3'}, scene:0, scenes:[{nodes:[0]}],
    nodes:[{mesh:0,name:'MG3'}], meshes:[{primitives:[{attributes:{POSITION:0,NORMAL:1,COLOR_0:2},indices:3,material:0}]}],
    materials:[{pbrMetallicRoughness:{metallicFactor:.42,roughnessFactor:.64}}],accessors:[],bufferViews:[]};
const buffers=[];
let size=0;
function add(array,type,components) {
    const buffer=out.bufferViews.length;
    const a={bufferView:buffer,componentType:array instanceof Float32Array ? 5126 : 5123,count:array.length/components,type};
    if (!buffer) {
        a.min=[0,1,2].map(k=>Math.min(...array.filter((_,i)=>i%3===k)));
        a.max=[0,1,2].map(k=>Math.max(...array.filter((_,i)=>i%3===k)));
    }
    out.accessors.push(a);
    out.bufferViews.push({buffer:0,byteOffset:size,byteLength:array.byteLength});
    buffers.push(Buffer.from(array.buffer),Buffer.alloc((-array.byteLength)&3));
    size+=(array.byteLength+3)&~3;
}
if (unique.size>=65536 || indices.length!==72798) throw Error('Unexpected MG3 geometry');
add(new Float32Array(xyz),'VEC3',3);
add(new Float32Array(normals),'VEC3',3);
add(new Float32Array(colors),'VEC4',4);
add(new Uint16Array(indices),'SCALAR',1);
out.buffers=[{byteLength:size}];
const json=Buffer.from(JSON.stringify(out));
const header=Buffer.concat([json,Buffer.alloc((-json.length)&3,32)]);
const words=(...values)=>Buffer.from(new Uint32Array(values).buffer);
fs.writeFileSync(path.join(__dirname,'../project_bundeswehr/components/infantry/MG3.glb'),Buffer.concat([
    words(0x46546c67,2,28+header.length+size,header.length,0x4e4f534a),header,words(size,0x004e4942),...buffers]));
console.log(unique.size, indices.length/3, out.accessors[0]);

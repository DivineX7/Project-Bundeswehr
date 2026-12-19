const fs = require('node:fs');
const path = require('node:path');
const root=path.dirname(__dirname);
const three=path.resolve(path.dirname(require.resolve('three')),'..');
const get=k=>fs.readFileSync(path.join(three,k),'utf8');
const sources=['build/three.min.js','examples/js/loaders/GLTFLoader.js','examples/js/controls/OrbitControls.js'];
const libs='/* '+get('LICENSE')+' */\n'+sources.map(get).join('\n;\n');
const html=fs.readFileSync(path.join(__dirname,'vorschau.html'),'utf8')
  .replace('    scene.add(model);',()=>require('./tarnung.cjs')+'\n    scene.add(model);')
  .replace('/* THREE_LIBS */',()=>libs)
  .replace('@@GLB@@',fs.readFileSync(path.join(root,'marder_test/Marder.glb')).toString('base64'));
fs.writeFileSync(path.join(root,'Marder-3D.html'),html);

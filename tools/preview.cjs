const fs = require('node:fs');
const path = require('node:path');
const root=path.dirname(__dirname);
const libs=require('./three.cjs');
const html=fs.readFileSync(path.join(__dirname,'preview.html'),'utf8')
  .replace('    scene.add(model);',()=>require('./camouflage.cjs')+'\n    scene.add(model);')
  .replace('/* THREE_LIBS */',()=>libs)
  .replace('@@GLB@@',fs.readFileSync(path.join(root,'project_bundeswehr/components/marder/Marder.glb')).toString('base64'));
fs.writeFileSync(path.join(__dirname,'Marder-3D.html'),html);

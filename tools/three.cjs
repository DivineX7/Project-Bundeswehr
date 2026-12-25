const fs = require('node:fs');
const path = require('node:path');
const three=path.resolve(path.dirname(require.resolve('three')),'..');
const get=k=>fs.readFileSync(path.join(three,k),'utf8');
const sources=['build/three.min.js','examples/js/loaders/GLTFLoader.js','examples/js/controls/OrbitControls.js'];
module.exports='/* '+get('LICENSE')+' */\n'+sources.map(get).join('\n;\n');

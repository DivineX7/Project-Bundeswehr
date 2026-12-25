// Share the actual Godot fragment function between both offline renders.
const fs = require('node:fs');
const path = require('node:path');
const src = fs.readFileSync(path.join(__dirname,'../project_bundeswehr/components/marder/main.gd'),'utf8');
const glsl = src.match(/vec3 marder_finish[\s\S]*?\n}/)[0];
function coat(model,fn){
  const hull=model.getObjectByName('Hull');
  model.updateMatrixWorld(true);
  for(const name of ['Hull','Ramp','Turret','Gun']){
    const part=model.getObjectByName(name);
    const rest=hull.matrixWorld.clone().invert().multiply(part.matrixWorld);
    part.traverse(o=>{
      if(!o.isMesh || o.material.name!=='Tarnlack') return;
      if(o!==part && o.parent!==part) return;
      if(o!==part && ['Ramp','Turret','Gun','MILAN'].includes(o.name)) return;
      o.material=o.material.clone();
      o.material.onBeforeCompile=s=>{
        s.uniforms.restPose={value:rest};
        s.vertexShader='uniform mat4 restPose; varying vec3 restPosition;\n'+s.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nrestPosition=(restPose*vec4(position,1.)).xyz;');
        s.fragmentShader='varying vec3 restPosition;\n'+fn+'\n'+s.fragmentShader.replace('#include <map_fragment>','#include <map_fragment>\ndiffuseColor.rgb=marder_finish(diffuseColor.rgb,restPosition);');
      };
    });
  }
}
module.exports='('+coat.toString()+')(model,'+JSON.stringify(glsl)+');';

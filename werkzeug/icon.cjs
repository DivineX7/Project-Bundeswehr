// Offline render. Reuse the bundled MIT-licensed three.js build in the local viewer.
const fs = require('node:fs');
const path = require('node:path');
const {chromium} = require(process.argv[2] || 'playwright');
const base = path.dirname(__dirname);
const read = (file,enc='utf8') => fs.readFileSync(path.join(base,file),enc);
const libs = read('Marder-3D.html').split('<script>')[1].split('</script>')[0];
const bytes = read('marder_test/Marder.glb','base64');
(async()=>{
  const browser = await chromium.launch({channel:'msedge',headless:true,args:['--enable-unsafe-swiftshader','--disable-background-networking']});
  try {
    const page = await browser.newPage({offline:true});
    await page.addScriptTag({content:libs});
    await page.addScriptTag({content:'window.applyCoat=function(model){'+require('./tarnung.cjs')+'}'});
    const render = await page.evaluate(async data=>{
      const {scene:model} = await new Promise((ok,fail)=>new THREE.GLTFLoader().parse(Uint8Array.from(atob(data),c=>c.charCodeAt(0)).buffer,'',ok,fail));
      window.applyCoat(model);
      const scene = new THREE.Scene();
      const gl = new THREE.WebGLRenderer({antialias:true,alpha:true,preserveDrawingBuffer:true});
      gl.outputEncoding = THREE.sRGBEncoding;
      gl.shadowMap.enabled = true;
      gl.shadowMap.type = THREE.PCFSoftShadowMap;
      scene.add(model, new THREE.HemisphereLight(0xfffefa,0xc0c9d0,1.35));
      const key = new THREE.DirectionalLight(0xfff3dc,2.7);
      key.position.set(6,9,-4);
      key.castShadow=true;
      key.shadow.mapSize.set(2048,2048);
      key.shadow.normalBias=.012;
      const rim = new THREE.DirectionalLight(0xccddff,2);
      rim.position.set(-5,4,4);
      scene.add(key,rim);
      model.traverse(o=>{if(o.isMesh) o.castShadow=o.receiveShadow=true});
      function take(x,y,z,w,h,width,height){
        const cam=new THREE.OrthographicCamera(-w/2,w/2,h/2,-h/2,0.1,100);
        cam.position.set(x,y+1.53,z);
        cam.lookAt(0,1.53,0);
        gl.setSize(width,height);
        gl.render(scene,cam);
        return gl.domElement.toDataURL().split(',')[1];
      }
      const icon=take(12,3.8,-6,8.35,5.01,600,360);
      model.getObjectByName('Ramp').rotation.x=1.47;
      const rear=take(6,3.8,11,10,6,900,540);
      model.getObjectByName('Ramp').rotation.x=0;
      scene.overrideMaterial=new THREE.MeshBasicMaterial({color:0xffffff,side:THREE.DoubleSide});
      gl.shadowMap.enabled=false;
      const mark=take(12,.13,0,7.36,3.68,384,192);
      return {icon,rear,mark};
    },bytes);
    for (const [file,key] of (process.argv.includes('--mark-only') ? [['marder_test/Marder-Mark.png','mark']] : [['marder_test/Marder-Icon.png','icon'],['werkzeug/Rampe.png','rear'],['marder_test/Marder-Mark.png','mark']]))
      fs.writeFileSync(path.join(base,file),Buffer.from(render[key],'base64'));
  } finally {await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});

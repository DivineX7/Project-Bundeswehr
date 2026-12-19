// Offline render. Reuse the bundled MIT-licensed three.js build in the local viewer.
const fs = require('node:fs');
const path = require('node:path');
const {chromium} = require(process.argv[2] || 'playwright');
const base = path.dirname(__dirname);
const read = (file,enc='utf8') => fs.readFileSync(path.join(base,file),enc);
const libs = read('Marder-3D.html').split('<script>')[1].split('</script>')[0];
const bytes = read('fuchs/Fuchs.glb','base64');
(async()=>{
  const browser = await chromium.launch({channel:'msedge',headless:true,args:['--enable-unsafe-swiftshader','--disable-background-networking']});
  try {
    const page = await browser.newPage({offline:true});
    await page.addScriptTag({content:libs});
    const render = await page.evaluate(async data=>{
      const {scene:model} = await new Promise((ok,fail)=>new THREE.GLTFLoader().parse(Uint8Array.from(atob(data),c=>c.charCodeAt(0)).buffer,'',ok,fail));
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
      const icon=take(11,4,-8,8.35,5.01,600,360);
      scene.overrideMaterial = new THREE.MeshBasicMaterial({color:0xffffff,side:THREE.DoubleSide});
      const mark=take(14,0.55,-0.75,7.5,3.75,384,192);
      scene.overrideMaterial = null;
      model.getObjectByName('DoorL').rotation.y=-1.7; model.getObjectByName('DoorR').rotation.y=1.7;
      const rear=take(6,3.8,11,10,6,900,540);
      const ammo=take(10,4,9,8.7,5.22,600,360);
      return {icon,rear,mark,ammo};
    },bytes);
    if (!process.argv.includes('--mark-only'))
      fs.writeFileSync(path.join(base,'fuchs/FuchsAmmo.png'),Buffer.from(render.ammo,'base64'));
    if (process.argv.includes('--ammo-only')) return;
    fs.writeFileSync(path.join(base,'fuchs/FuchsMark.png'),Buffer.from(render.mark,'base64'));
    if (process.argv.includes('--mark-only')) return;
    for (const [file,key] of [['fuchs/Fuchs.png','icon'],['werkzeug/FuchsRear.png','rear']])
      fs.writeFileSync(path.join(base,file),Buffer.from(render[key],'base64'));
  } finally {await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});

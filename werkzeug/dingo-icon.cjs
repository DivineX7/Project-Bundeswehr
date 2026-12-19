// Offline render. Reuse the bundled MIT-licensed three.js build in the local viewer.
const fs = require('node:fs');
const path = require('node:path');
const {chromium} = require(process.argv[2] || 'playwright');
const base = path.dirname(__dirname);
const read = (file,enc='utf8') => fs.readFileSync(path.join(base,file),enc);
const libs = read('Marder-3D.html').split('<script>')[1].split('</script>')[0];
const bytes = read('dingo/Dingo.glb','base64');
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
      model.rotation.y=Math.PI/2; scene.add(model, new THREE.HemisphereLight(0xfffefa,0xc0c9d0,1.35));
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
        cam.position.set(x,y+1.59,z);
        cam.lookAt(0,1.59,0);
        gl.setSize(width,height);
        gl.render(scene,cam);
        return gl.domElement.toDataURL().split(',')[1];
      }
      // The purchase tile fills a 68 x 56 rectangle. Keep the camera aspect in sync.
      const icon=take(11,4,-8,8.5,7,544,448);
      scene.overrideMaterial = new THREE.MeshBasicMaterial({color:0xffffff,side:THREE.DoubleSide});
      // White profile for UnitFigures. Keep the wheels and the roof gun legible.
      const mark=take(14,1.3,-4,6.9,3.68,360,192);
      return {icon,mark};
    },bytes);
    if (!process.argv.includes('--mark-only')) fs.writeFileSync(path.join(base,'dingo/Dingo.png'),Buffer.from(render.icon,'base64'));
    fs.writeFileSync(path.join(base,'dingo/DingoMark.png'),Buffer.from(render.mark,'base64'));
  } finally {await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});

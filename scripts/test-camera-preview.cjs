const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),path=require('node:path');
const root=path.join(__dirname,'..'),h=fs.readFileSync(path.join(root,'CameraPro/CameraWeb/index.html'),'utf8'),swift=fs.readFileSync(path.join(root,'CameraPro/CameraEngine.swift'),'utf8'),controller=fs.readFileSync(path.join(root,'CameraPro/App.swift'),'utf8');
const script=[...h.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m=>m[1]).find(s=>s.includes('function normalizeZoom4414'));
new vm.Script(script);
const cut=(a,b)=>{const i=script.indexOf(a),j=script.indexOf(b,i);assert(i>=0&&j>i,a+' / '+b);return script.slice(i,j);};
const ctx=vm.createContext({});vm.runInContext('let front=false,sessionMacro418=false,nativeCaps={min:.5,max:20};'+cut('function normalizeZoom4414','setZoom=async function(n)'),ctx);
for(let i=0;i<30;i++){for(const z of [.5,.6,.7,.8,.9,1,2,20])assert.equal(vm.runInContext('clampNativeZoom('+z+')',ctx),z);assert.equal(vm.runInContext('normalizeZoom4414(1,false,false)',ctx),1);assert.equal(vm.runInContext('clampNativeZoom(.1)',ctx),.5);assert.equal(vm.runInContext('clampNativeZoom(25)',ctx),20);}
vm.runInContext('front=true;nativeCaps={min:1,max:5}',ctx);assert.equal(vm.runInContext('clampNativeZoom(.5)',ctx),1);
assert(swift.includes('.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera'));
assert(controller.includes('generation == self.previewGeneration'));
assert(script.includes('await syncPreview421(true)'));
assert(script.includes("await native('previewRebuild')"));
assert(!script.includes('if(ready){stopCamera();sleeping=true;}set440(true)'));
assert(script.includes('panelObserver421.observe'));
console.log('PASS: 30 zoom range cycles and preview recovery source checks (not a hardware test)');

// Exercise the real UI resume functions with a deterministic fake native bridge.
(async()=>{
 const els=new Map(),calls=[];
 const el=id=>{if(!els.has(id))els.set(id,{hidden:true,style:{},getBoundingClientRect:()=>({x:2,y:3,width:200,height:300})});return els.get(id);};
 const mock=vm.createContext({$:el,console,clearTimeout,setTimeout,layoutPreview(){},native:async(op,p)=>{calls.push(op);return true;},canShoot:()=>true,requestMark(){},activity(){},camMessage(m){throw Error(m)},wakeCamera:async()=>{calls.push('wake');return true},startCamera:async()=>{calls.push('start');return true}});
 vm.runInContext("let geometryKey='',nativeRect='',flashTimer=0,cameraBusy=false,waking=false,sleeping=false,dimmed=false,ready=true,lastMarkKey='',front=false,nativeCaps={front:false};"+cut('async function syncPreview421','let panelWasOpen421='),mock);
 for(let i=0;i<30;i++){
   calls.length=0;vm.runInContext('ready=true;sleeping=false;nativeCaps.front=false',mock);
   assert.deepEqual(await Promise.all([vm.runInContext('resumePreview421()',mock),vm.runInContext('resumePreview421()',mock)]),[true,true]);
   assert.deepEqual(calls,['rect','previewResume']);
   calls.length=0;vm.runInContext('ready=false',mock);
   assert.equal(await vm.runInContext('resumePreview421()',mock),true);
   assert.deepEqual(calls,['rect','previewResume','wake']);
   calls.length=0;vm.runInContext('ready=true;nativeCaps.front=true',mock);
   assert.equal(await vm.runInContext('resumePreview421()',mock),true);
   assert.deepEqual(calls,['rect','previewResume','start']);
   calls.length=0;el('idleOverlay').hidden=false;vm.runInContext('sleeping=true',mock);
   assert.equal(await vm.runInContext('resumePreview421()',mock),false);
   assert.deepEqual(calls,[]);el('idleOverlay').hidden=true;
 }
 console.log('PASS: 30 simulated modal resume, wake, lens change and intentional sleep cycles');
})().catch(e=>{console.error(e);process.exitCode=1;});

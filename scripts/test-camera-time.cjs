// Run with stock Node.js; no packages or iOS SDK required.
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const path = require('node:path');
const html = fs.readFileSync(path.join(__dirname,'../CameraPro/CameraWeb/index.html'),'utf8');
const scripts = [...html.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m=>m[1]);
assert(scripts.length, 'embedded JavaScript is missing');
for(const script of scripts) new vm.Script(script);
const script = scripts.find(s=>s.includes('function validateSettings'));
assert(script);
const between=(a,b)=>{const i=script.indexOf(a),j=script.indexOf(b,i);assert(i>=0&&j>i,a);return script.slice(i,j);};
const core = between('const $=id=>','let S;try') + '\n' +
  between('function dateText(', '// V4.4.6:') + '\n' +
  between('function validTime446(', 'let timeDraft446') + '\n' +
  between('function snapshot(', '\n') + '\n' +
  between('function resetSessionTime419(', 'window.nativeBackground=') + '\n' +
  between('window.nativeBackground=', 'window.nativeCameraInterrupted=');
const els = new Map();
const element=id=>{if(!els.has(id))els.set(id,{hidden:true,value:'',textContent:'',style:{}});return els.get(id)};
let stores=[],toasts=[],markCount=0;
const ctx=vm.createContext({document:{getElementById:element},window:{},console,
  syncHardware(){},clearGalleryWarm417(){},stopCamera(){},defaultLens418(){},
  initialPersist(){stores.push(vm.runInContext('settingsForStorage419(S)',ctx));},
  flushSettings(){stores.push(vm.runInContext('settingsForStorage419(S)',ctx));},
  persist(){stores.push(vm.runInContext('settingsForStorage419(S)',ctx));},
  requestMark(){markCount++},updateSettingsButtons416(){},openQuick(){},toast(t){toasts.push(t)},
  canShoot(){return false},wakeCamera(){},crypto:require('node:crypto').webcrypto});
vm.runInContext(core+'\nlet S=clone(defaults), nativeAppActive=true, shutterQueued=0, sleeping=false, dimmed=false, ready=false, lastMarkKey="",timeCommit446=null,timeDraft446=null,timeView446=null;',ctx);
const run=code=>vm.runInContext(code,ctx);
const old='2020-01-02T03:04';
for(let i=0;i<10;i++){
  run(`S=validateSettings({timeMode:'custom',customTime:'${old}',station:'測試站',favorites:['測試站'],timeFormat:'second'});`);
  assert.equal(run('S.timeMode'),'now');
  assert.equal(run('S.customTime'),'');
  assert.equal(run('S.station'),'測試站');
  assert.equal(run('S.favorites[0]'),'測試站');
  assert.equal(run('S.timeFormat'),'second');
  const now=Date.now();
  assert.equal(run(`snapshot(${now}).time`),run(`dateText(${now},S.timeFormat)`));
  run(`S.timeMode='custom';S.customTime='${old}';`);
  assert.equal(run('snapshot(Date.now()).timeMode'),'custom','manual selection is available within the session');
  assert.equal(run('settingsForStorage419(S).timeMode'),'now');
  assert.equal(run('settingsForStorage419(S).customTime'),'');
  assert.equal(run('S.timeMode'),'custom','storage must not change the current session');
  element('timePicker446').hidden=false;
  run('timeDraft446=new Date();timeCommit446=()=>{};timeView446=new Date();window.nativeBackground();');
  assert.equal(run('S.timeMode'),'now');
  assert.equal(run('timeCommit446'),null);
  assert.equal(element('timePicker446').hidden,true);
  run('window.nativeForeground()');
  assert.equal(run('S.timeMode'),'now');
  assert.equal(element('timeMode').value,'now');
  assert.equal(run('snapshot(Date.now()).timeMode'),'now');
  run(`S.timeMode='custom';S.customTime='${old}';window.nativeForeground();`);
  assert.equal(run('S.timeMode'),'custom','non-background camera interruption does not reset manual selection');
}
assert(stores.every(s=>s.timeMode==='now'&&s.customTime===''));
assert(markCount>=10);
console.log('PASS: embedded JS syntax and 10 complete startup/background/foreground time-regression cycles');

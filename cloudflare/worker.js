// Camera Pro 4.1.0 engineering preview. Private R2, Firebase token verification.
const PROJECT='chiayi-camera-pro';
const ADMIN_UID='nSHRcFPMduPFksz3fViCHv1hI2l1';
const WEB_KEY='AIzaSyCjEoo4y0XVzkojZI_P6ciVKkeCpfdHwXk';
const MAX=350000, DAY=86400000;
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Methods':'GET,POST,PUT,DELETE,OPTIONS','Access-Control-Allow-Headers':'Authorization,Content-Type','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'};
function json(data,status=200){return new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json; charset=utf-8'}})}
function err(status,message){throw Object.assign(new Error(message),{status})}
function b64(v){return Uint8Array.from(atob(v.replace(/-/g,'+').replace(/_/g,'/').padEnd(Math.ceil(v.length/4)*4,'=')),x=>x.charCodeAt(0))}
function decode(v){return JSON.parse(new TextDecoder().decode(b64(v)))}
const valid=s=>typeof s==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(s);
let keys=null,until=0;
async function verify(req){
 const token=req.headers.get('Authorization')?.match(/^Bearer ([A-Za-z0-9_.-]+)$/)?.[1];if(!token||token.length>10000)err(401,'需有效登入憑證');
 const parts=token.split('.');if(parts.length!==3)err(401,'憑證無效');let h,p;try{h=decode(parts[0]);p=decode(parts[1])}catch{err(401,'憑證無效')}
 const now=Date.now()/1000;if(h.alg!=='RS256'||typeof h.kid!=='string'||p.aud!==PROJECT||p.iss!=='https://securetoken.google.com/'+PROJECT||!valid(p.sub)||!Number.isFinite(p.exp)||p.exp<=now||!Number.isFinite(p.iat)||p.iat>now+30||!Number.isFinite(p.auth_time)||p.auth_time>now+30)err(401,'憑證無效或過期');
 if(!keys||Date.now()>until){const r=await fetch('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com');if(!r.ok)err(503,'驗證服務暫時不可用');keys=(await r.json()).keys;until=Date.now()+300000;}
 let k=keys.find(x=>x.kid===h.kid);if(!k){until=0;err(401,'憑證金鑰未找到，請重試')}
 const pub=await crypto.subtle.importKey('jwk',k,{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['verify']);
 if(!await crypto.subtle.verify('RSASSA-PKCS1-v1_5',pub,b64(parts[2]),new TextEncoder().encode(parts[0]+'.'+parts[1])))err(401,'憑證簽章無效');
 const admin=p.sub===ADMIN_UID&&p.firebase?.sign_in_provider==='password';
 if(admin){const r=await fetch('https://identitytoolkit.googleapis.com/v1/accounts:lookup?key='+WEB_KEY,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({idToken:token})});if(!r.ok)err(401,'管理員登入已失效');const a=(await r.json()).users?.[0];if(!a||a.localId!==p.sub||a.disabled||Number(a.validSince||0)>p.auth_time)err(401,'管理員登入已失效');}
 return {uid:p.sub,admin,anonymous:p.firebase?.sign_in_provider==='anonymous'};
}
async function read(b,k){const o=await b.get(k);return o?await o.json():null}
async function write(b,k,d){await b.put(k,JSON.stringify(d),{httpMetadata:{contentType:'application/json'}})}
async function body(req,max=8192){const reader=req.body?.getReader();if(!reader)err(400,'缺少資料');let chunks=[],n=0;try{for(;;){const {done,value}=await reader.read();if(done)break;n+=value.length;if(n>max){await reader.cancel();err(413,'資料太大')}chunks.push(value)}}finally{reader.releaseLock()}const out=new Uint8Array(n);let pos=0;for(const c of chunks){out.set(c,pos);pos+=c.length}return out}
async function obj(req){try{return JSON.parse(new TextDecoder().decode(await body(req)))}catch(e){if(e.status)throw e;err(400,'資料格式錯誤')}}
function text(v,n=160){return typeof v==='string'?v.slice(0,n):''}
function key(uid){return 'devices/'+uid+'.json'}
function photoKey(uid,id){return 'photos/'+uid+'/'+id+'.jpg'}
async function audit(b,who,action,target=''){await write(b,'audit/'+Date.now()+'-'+crypto.randomUUID()+'.json',{who,action,target,at:Date.now()})}
async function list(b,prefix,cursor,meta=false){return b.list({prefix,limit:20,...(cursor?{cursor}:{}),...(meta?{include:['customMetadata']}: {})})}
async function adminCheck(b,user){if(!user.admin)err(403,'無管理權限')}
const activityKey=uid=>'activity/'+uid+'.json';
const META=(v)=>{try{return decode(v||'')}catch{return {}}};
export default {async fetch(req,env){try{
 const u=new URL(req.url),p=u.pathname,m=req.method,b=env.PHOTOS;
 if(m==='OPTIONS')return new Response(null,{status:204,headers:cors});
 if(p==='/'||p==='/health'){return json({service:'camera-pro-api',version:'4.1.0-preview',r2:!!b})}
 if(p==='/admin'&&m==='GET')return new Response(ADMIN_HTML,{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','X-Frame-Options':'DENY','Referrer-Policy':'no-referrer','Content-Security-Policy':"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src blob:; connect-src 'self' https://identitytoolkit.googleapis.com; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"}});
 if(!b)err(503,'R2 未綁定');const a=await verify(req);
 if(p==='/api/register'&&m==='POST'){
  if(!a.anonymous)err(403,'需要匿名裝置驗證');let q=await obj(req);if(q.consent!==true||q.noticeVersion!=='2026-11-30')err(400,'尚未同意工作照片同步');
  let d=await read(b,key(a.uid));if(!d){d={uid:a.uid,status:'pending',alias:'',device:text(q.device,100),createdAt:Date.now(),noticeVersion:q.noticeVersion};await write(b,key(a.uid),d)}
  return json({uid:a.uid,status:d.status});
 }
 if(p==='/api/status'&&m==='GET'){let d=await read(b,key(a.uid));return json({uid:a.uid,status:d?.status||'unregistered'})}
 let match=p.match(/^\/api\/photo\/([A-Za-z0-9_-]{1,128})$/);
 if(match&&m==='PUT'){
  let d=await read(b,key(a.uid));if(!a.anonymous||d?.status!=='approved')err(403,'裝置未獲雲端授權');
  let q=await objLarge(req), bytes;try{bytes=b64(q.jpeg)}catch{err(400,'JPEG 格式錯誤')}
  if(bytes.length<4||bytes.length>MAX||bytes[0]!==255||bytes[1]!==216||bytes[bytes.length-2]!==255||bytes[bytes.length-1]!==217)err(400,'JPEG 格式或大小錯誤');
  const now=Date.now(),captured=Number(q.capturedAt);if(!Number.isFinite(captured)||captured<now-31*DAY||captured>now+DAY)err(400,'照片拍攝日期不在同步範圍');
  const id=match[1],pk=photoKey(a.uid,id),prev=await b.head(pk),day=new Date(now).toISOString().slice(0,10);let activity=await read(b,activityKey(a.uid))||{};
  // Best-effort per-device daily limit; not a billing hard cap (concurrent requests can race).
  if(activity.day!==day){activity.day=day;activity.dayCount=0}if(!prev&&Number(activity.dayCount||0)>=200)err(429,'達裝置每日上傳上限');
  const meta={uid:a.uid,id,capturedAt:captured,updatedAt:now,station:text(q.station,100),task:text(q.task,100),engineer:text(q.engineer,60),company:'益能科技'};
  await b.put(pk,bytes,{httpMetadata:{contentType:'image/jpeg'},customMetadata:{meta:btoa(String.fromCharCode(...new TextEncoder().encode(JSON.stringify(meta))))}});
  if(!prev)activity.dayCount=Number(activity.dayCount||0)+1;activity.lastSeen=now;activity.lastIP=text(req.headers.get('CF-Connecting-IP'),64);await write(b,activityKey(a.uid),activity);return json({ok:true});
 }
 if(p.startsWith('/api/admin/')){
  await adminCheck(b,a);
  if(p==='/api/admin/devices'&&m==='GET'){
   const r=await list(b,'devices/',u.searchParams.get('cursor'));const devices=await Promise.all(r.objects.map(async o=>{let d=await read(b,o.key);if(!d)return null;let a=await read(b,activityKey(d.uid));return {...d,...(a&&Date.now()-Number(a.lastSeen||0)<=30*DAY?a:{})}}));await audit(b,a.uid,'list-devices');return json({items:devices.filter(Boolean),cursor:r.truncated?r.cursor:null});
  }
  const dev=p.match(/^\/api\/admin\/device\/([A-Za-z0-9_-]{1,128})$/);
  if(dev&&m==='POST'){let d=await read(b,key(dev[1]));if(!d)err(404,'找不到裝置');let q=await obj(req);if(['approved','blocked','pending'].includes(q.status))d.status=q.status;if(typeof q.alias==='string')d.alias=text(q.alias,80);await write(b,key(dev[1]),d);await audit(b,a.uid,'update-device',dev[1]);return json({ok:true})}
  if(p==='/api/admin/photos'&&m==='GET'){let uid=u.searchParams.get('uid');if(uid&&!valid(uid))err(400,'UID 格式錯誤');let r=await list(b,'photos/'+(uid?uid+'/':''),u.searchParams.get('cursor'),true);await audit(b,a.uid,'list-photos',uid||'all');return json({items:r.objects.map(o=>({key:o.key,size:o.size,...META(o.customMetadata?.meta)})),cursor:r.truncated?r.cursor:null});}
  const photo=p.match(/^\/api\/admin\/photo\/([A-Za-z0-9_-]{1,128})\/([A-Za-z0-9_-]{1,128})$/);
  if(photo&&m==='GET'){let k=photoKey(photo[1],photo[2]),o=await b.get(k);if(!o)err(404,'照片不存在');await audit(b,a.uid,'read-photo',k);return new Response(o.body,{headers:{...cors,'Content-Type':'image/jpeg','Content-Disposition':'inline'}})}
  if(photo&&m==='DELETE'){let k=photoKey(photo[1],photo[2]);await b.delete(k);await audit(b,a.uid,'delete-photo',k);return json({ok:true})}
 }
 return json({error:'找不到此功能'},404);
 }catch(e){return json({error:e.status?e.message:'服務暫時不可用'},e.status||500)}}};
async function objLarge(req){try{return JSON.parse(new TextDecoder().decode(await body(req,500000)))}catch(e){if(e.status)throw e;err(400,'資料格式錯誤')}}
const ADMIN_HTML=`<!doctype html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>維運相機 Pro｜管理後台</title><style>body{font:16px system-ui,sans-serif;margin:0;background:#f5f6f8;color:#17242d}main{max-width:1080px;margin:auto;padding:24px}section,article{background:white;border:1px solid #dbe1e8;border-radius:10px;padding:16px;margin:12px 0}button,input,select{font:inherit;padding:8px;margin:4px;border:1px solid #b9c7d0;border-radius:6px}button{cursor:pointer;background:#e9f1f8}h1{font-size:24px}small{color:#52616c;overflow-wrap:anywhere}#photos{display:grid;grid-template-columns:repeat(auto-fill,minmax(235px,1fr));gap:10px}#photos article{margin:0;overflow-wrap:anywhere}img{max-width:100%;height:auto} [hidden]{display:none!important}</style><main><h1>維運相機 Pro｜管理後台</h1><small>授權公司工作照片 · 不含手機私人相簿</small><section id="login"><input id="email" type="email" placeholder="管理員電子郵件"><input id="pw" type="password" placeholder="密碼"><button id="sign">登入</button></section><p id="msg" role="status"></p><div id="panel" hidden><button id="out">登出</button><button id="reload">重新整理裝置</button><h2>裝置管理</h2><div id="devices"></div><button id="moreD" hidden>載入更多裝置</button><h2>工作相簿</h2><label>裝置 <select id="filter"><option value="">所有裝置</option></select></label><input id="query" placeholder="站點、工程師、日期或維運內容"><button id="load">查詢相簿</button><div id="photos"></div><button id="moreP" hidden>載入更多照片</button></div></main><script>
const $=id=>document.getElementById(id);let token='',dc=null,pc=null,rows=[],urls=[];const mk=(tag,t)=>{let e=document.createElement(tag);if(t!==undefined)e.textContent=t;return e};const btn=(t,f)=>{let e=mk('button',t);e.onclick=()=>Promise.resolve(f()).catch(show);return e};function show(e){$('msg').textContent=e.message||String(e)}
async function api(path,method='GET',data){let r=await fetch(path,{method,headers:{Authorization:'Bearer '+token,...(data?{'Content-Type':'application/json'}:{})},...(data?{body:JSON.stringify(data)}:{})});if(!r.ok){let d=await r.json().catch(()=>({}));throw Error(d.error||'請求失敗 '+r.status)}return r}
$('sign').onclick=async()=>{try{let r=await fetch('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${WEB_KEY}',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:$('email').value,password:$('pw').value,returnSecureToken:true})});$('pw').value='';let d=await r.json();if(!r.ok)throw Error('登入失敗：'+(d.error?.message||''));token=d.idToken;await devices(true);$('login').hidden=true;$('panel').hidden=false;show('登入成功');}catch(e){token='';show(e)}};
$('out').onclick=()=>location.reload();$('reload').onclick=()=>devices(true).catch(show);$('moreD').onclick=()=>devices(false).catch(show);
async function devices(reset){if(reset){dc=null;$('devices').replaceChildren();$('filter').replaceChildren(new Option('所有裝置',''))}let d=await(await api('/api/admin/devices'+(dc?'?cursor='+encodeURIComponent(dc):''))).json();for(const x of d.items){let a=mk('article'),title=mk('b',x.alias||'裝置 '+x.uid.slice(0,8));a.append(title,mk('p',x.device+'｜'+x.status),mk('small','UID：'+x.uid),mk('p','最近連線：'+(x.lastSeen?new Date(x.lastSeen).toLocaleString():'尚未同步')+'｜IP：'+(x.lastIP||'—')));let alias=mk('input');alias.placeholder='自訂暱稱';alias.value=x.alias||'';a.append(alias,btn('儲存暱稱',async()=>{await api('/api/admin/device/'+x.uid,'POST',{alias:alias.value});await devices(true)}),btn('核准同步',async()=>{await api('/api/admin/device/'+x.uid,'POST',{status:'approved'});await devices(true)}),btn('停用同步',async()=>{if(confirm('停止此裝置未來的雲端同步？')){await api('/api/admin/device/'+x.uid,'POST',{status:'blocked'});await devices(true)}}),btn('查看相簿',()=>{$('filter').value=x.uid;return photos(true)}));$('devices').append(a);$('filter').append(new Option(x.alias||x.uid.slice(0,8),x.uid))}dc=d.cursor;$('moreD').hidden=!dc}
$('load').onclick=()=>photos(true).catch(show);$('moreP').onclick=()=>photos(false).catch(show);$('query').oninput=render;
async function photos(reset){if(reset){pc=null;rows=[]}let q=new URLSearchParams();if($('filter').value)q.set('uid',$('filter').value);if(pc)q.set('cursor',pc);let d=await(await api('/api/admin/photos?'+q)).json();rows.push(...d.items);pc=d.cursor;$('moreP').hidden=!pc;render()}
function render(){for(let u of urls)URL.revokeObjectURL(u);urls=[];let q=$('query').value.toLowerCase();$('photos').replaceChildren();for(let x of rows.filter(x=>[x.station,x.task,x.engineer,new Date(x.capturedAt).toLocaleDateString(),x.uid].join(' ').toLowerCase().includes(q)).sort((a,b)=>b.capturedAt-a.capturedAt)){let a=mk('article');a.append(mk('b',x.station||'未選站點'),mk('p',[x.task,x.engineer].filter(Boolean).join('｜')),mk('small',new Date(x.capturedAt).toLocaleString()+'｜'+Math.round(x.size/1024)+' KB'),mk('br'));if(!x.uid||!x.id)continue;let path='/api/admin/photo/'+x.uid+'/'+x.id;let im=mk('img');a.append(btn('顯示照片',async()=>{let blob=await(await api(path)).blob();let u=URL.createObjectURL(blob);urls.push(u);im.src=u}),btn('下載',async()=>{let blob=await(await api(path)).blob();let u=URL.createObjectURL(blob),link=mk('a');link.href=u;link.download=x.id+'.jpg';link.click();setTimeout(()=>URL.revokeObjectURL(u),10000)}),btn('刪除雲端照片',async()=>{if(confirm('只刪除雲端副本，確認？')){await api(path,'DELETE');rows=rows.filter(r=>r.key!==x.key);render()}}),im);$('photos').append(a)}}
</script></html>`;

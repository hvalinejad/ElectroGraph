// Local-only structured event logging. No remote telemetry.
const egToken='__EG_SESSION_TOKEN__';
let egQueue=[],egTimer=0,egBusy=false,egConnected=null;
const egStatus=document.createElement('span');
egStatus.className='badge';egStatus.id='localLogStatus';egStatus.setAttribute('role','status');
$('mode').after(egStatus);
function egLogStatus(ok){egConnected=ok;egStatus.textContent=lang==='fa'?(ok===null?'◌ اتصال لاگ':ok?'● لاگ محلی':'⚠ قطع لاگ'):(ok===null?'◌ Connecting log':ok?'● Local log':'⚠ Log disconnected');egStatus.title=lang==='fa'?'رویدادها در CMD ثبت می‌شوند':'Events are recorded in the CMD window';egStatus.style.color=ok===false?'#f59e0b':'';}
function egState(){return {tab,language:lang,theme,selected,domain,scope,filters:[...activeTypes],contextEdges:showEdges,motion:motionEnabled(),zoom:+scale.toFixed(2),fullscreen:graphIsFull()?'graph':document.fullscreenElement?'app':'off'};}
function egLog(event,detail={}){if(egQueue.length>=200)egQueue.shift();egQueue.push({event,detail});clearTimeout(egTimer);egTimer=setTimeout(egFlush,160);}
async function egFlush(){if(egBusy||!egQueue.length)return;egBusy=true;const batch=egQueue.splice(0,30);try{const r=await fetch('/events',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:egToken,events:batch}),cache:'no-store'});if(!r.ok)throw Error('HTTP '+r.status);egLogStatus(true);}catch(e){egLogStatus(false);console.warn('Local CMD logger unavailable',e);}finally{egBusy=false;if(egQueue.length)egTimer=setTimeout(egFlush,160);}}
const egOrigGraph=renderGraph;
renderGraph=function(){const start=performance.now();const result=egOrigGraph();egLog('GRAPH_LAYOUT',{nodes:document.querySelectorAll('.atlas-node').length,visibleEdges:document.querySelectorAll('.atlas-edge').length,highlightedEdges:document.querySelectorAll('.atlas-edge.lit').length,highlightedNodes:currentFocus.size,layoutMs:Math.round(performance.now()-start),...egState()});return result;};
const egOrigPath=findPath;
findPath=async function(){const input={from:$('from').value,to:$('to').value,directed:$('directed').checked,kind:$('pathKind').value};egLog('PATH_SEARCH',input);try{await egOrigPath();egLog('PATH_RESULT',{...input,found:!!path,nodes:path?.nodes||[],edges:path?.edges?.length||0,status:pathMessage||'ok'});}catch(e){egLog('ERROR',{message:String(e)});throw e;}};
const egOrigSelect=select;
select=function(id,...args){const result=egOrigSelect(id,...args);egLog('FORMULA_SELECTED',{id,formula:nodes?.get(id)?.equation||'',latex:nodes?.get(id)?.latex||'',...egState()});return result;};
const egOrigSync=syncFullscreen;
syncFullscreen=function(){const result=egOrigSync();egLogStatus(egConnected);return result;};
document.addEventListener('click',e=>{const target=e.target.closest('button,a,[role=button],summary');if(!target)return;const action=target.id||target.dataset.tab||target.dataset.id||target.classList[0]||target.tagName;const ref=target.tagName.toLowerCase()==='a'?target.href:null;setTimeout(()=>egLog('UI_ACTION',{action,reference:ref,...egState()}),0);},true);
document.addEventListener('change',e=>{if(!e.target.matches('input,select'))return;const control=e.target.id||e.target.closest('#types')?.id||'filter';setTimeout(()=>egLog('SETTING_CHANGED',{control,value:e.target.type==='checkbox'?e.target.checked:e.target.value,...egState()}),0);},true);
let egSearchTimer;document.addEventListener('input',e=>{if(!['search','sourceFilter'].includes(e.target.id))return;clearTimeout(egSearchTimer);const control=e.target.id;egSearchTimer=setTimeout(()=>egLog('SEARCH',{control,query:$(control).value,highlighted:currentFocus.size}),450);});
let egWheelTimer; $('svg').addEventListener('wheel',()=>{clearTimeout(egWheelTimer);egWheelTimer=setTimeout(()=>egLog('GRAPH_ZOOM',{...egState()}),350);},{passive:true});
let egDragStart=null;$('svg').addEventListener('pointerdown',()=>{egDragStart={...pan};});function egDragEnd(){if(egDragStart&&Math.hypot(pan.x-egDragStart.x,pan.y-egDragStart.y)>1)egLog('GRAPH_PAN',{x:Math.round(pan.x),y:Math.round(pan.y),zoom:scale});egDragStart=null;}for(const ev of ['pointerup','pointercancel','lostpointercapture'])$('svg').addEventListener(ev,egDragEnd);
document.addEventListener('fullscreenchange',()=>egLog('FULLSCREEN',egState()));
document.addEventListener('keydown',e=>{if(!e.repeat&&['KeyF','Escape'].includes(e.code)&&!e.target.closest?.('input,textarea,select,[contenteditable]'))setTimeout(()=>egLog('KEYBOARD',{key:e.code,...egState()}),0);});
window.addEventListener('error',e=>egLog('BROWSER_ERROR',{message:String(e.message||'Resource error'),line:e.lineno||0}));
window.addEventListener('unhandledrejection',e=>egLog('BROWSER_ERROR',{message:String(e.reason)}));
const egOldError=console.error.bind(console);console.error=(...args)=>{egOldError(...args);egLog('BROWSER_ERROR',{message:args.map(String).join(' ')});};
window.addEventListener('pagehide',()=>{egQueue.push({event:'PAGE_CLOSED',detail:{}});try{navigator.sendBeacon('/events',new Blob([JSON.stringify({token:egToken,events:egQueue.splice(0,30)})],{type:'application/json'}));}catch{}});
egLogStatus(null);egLog('BROWSER_STARTED',{language:lang,theme});
init().then(()=>{egLog('DATA_READY',{mode:mode==='demo'?'portable':mode,formulas:data?.nodes?.length||0,relationships:data?.edges?.length||0,domains:data?.categories?.length||0});if(location.hash==='#selftest'&&data?.nodes?.length){setTimeout(testEngines,350)}});

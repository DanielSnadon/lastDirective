extends RefCounted
## Static self-contained touch control page. All state and effects come from
## the local Godot host; this page never runs its own game simulation.
const HTML := """<!doctype html>
<html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Last Directive · P2</title>
<style>
:root{color-scheme:dark;--bg:#0e2028;--card:#1b353b;--stroke:#4a6b6b;--gold:#e4c686;--aqua:#85dfd6;--ink:#ecf0e2}
*{box-sizing:border-box}body{margin:0;background:linear-gradient(145deg,#102b32,#0e2028);color:var(--ink);font:16px system-ui,sans-serif;min-height:100vh}
main{max-width:760px;margin:auto;padding:12px 12px max(16px,env(safe-area-inset-bottom))}h1{font-size:21px;margin:6px 0;color:var(--gold);letter-spacing:.04em}p{margin:8px 0;line-height:1.35}.card{background:var(--card);border:1px solid var(--stroke);border-radius:11px;padding:12px;margin:10px 0;box-shadow:0 6px 14px #0003}.muted{color:#afc5bf;font-size:14px}.gold{color:var(--gold)}.aqua{color:var(--aqua)}.row{display:flex;gap:8px;align-items:center;flex-wrap:wrap}.grow{flex:1;min-width:0}button,input,select{font:inherit;color:var(--ink);background:#10282f;border:1px solid var(--stroke);border-radius:8px;padding:10px;min-height:44px}button{touch-action:manipulation;cursor:pointer;font-weight:650}button:disabled,select:disabled{opacity:.42;cursor:default}button.primary{background:#315c59;border-color:var(--aqua);color:#eaffef}button.ready{background:#564729;border-color:var(--gold);color:#f4df9b}button:focus-visible,select:focus-visible,input:focus-visible{outline:2px solid var(--gold);outline-offset:2px}input{width:100%;letter-spacing:.3em;text-align:center;font-size:22px;max-width:280px}.stats{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;text-align:center}.stats strong{font-size:21px;display:block;color:var(--gold)}.board-scroll{overflow:auto;overscroll-behavior:contain}.board{display:grid;grid-template-columns:repeat(16,minmax(28px,1fr));gap:2px;min-width:492px;max-width:100%;touch-action:pan-x}.tile{min-height:31px;height:33px;padding:0;border-radius:4px;font-size:12px;font-weight:600;white-space:nowrap;background:#294744;border-color:#44605a;position:relative}.tile.road{background:#655d42;border-color:#8c7953;color:#f1ddad}.tile.obstacle{background:#293337;color:#9da9a7}.tile.occupied{background:#376962;color:#e5fff3}.tile.p1{box-shadow:inset 0 0 0 2px var(--gold)}.tile.p2{outline:2px solid var(--aqua);outline-offset:-2px;color:white}.tile.occupied::after{content:'·';position:absolute;right:2px;top:-3px;color:#c5ffcf}.actions{display:grid;grid-template-columns:1fr 1fr;gap:8px}.actions select{grid-column:span 2;width:100%}.status{min-height:38px;overflow-wrap:anywhere;line-height:1.35}.connection{font-size:14px;color:var(--aqua)}.offline{color:#ffcb9c}.split{display:grid;grid-template-columns:1fr 1fr;gap:8px}.split select{width:100%}.small{font-size:13px}.top{display:flex;align-items:center;justify-content:space-between;gap:8px}.top button{font-size:13px;min-height:36px;padding:6px 9px}.flash{color:#ffc7a6}#game[hidden],#pair[hidden]{display:none}
@media(max-width:639px){main{padding-top:8px}.card{padding:9px;margin:8px 0}.stats strong{font-size:19px}.status{min-height:22px;margin:5px 0}.actions select{margin-top:0}}@media(min-width:640px){.board{min-width:0}.tile{height:36px}.actions{grid-template-columns:2fr 1fr 1fr}.actions select{grid-column:auto}}@media(min-width:640px) and (max-height:450px){main{padding-top:5px}.card{padding:8px;margin:6px 0}.stats strong{font-size:18px}.status{min-height:18px}#game p{margin:4px 0}h1{font-size:19px;margin:3px 0}}@media(prefers-reduced-motion:no-preference){button{transition:background .12s,opacity .12s}}
</style></head>
<body><main><div class="top"><h1>LAST DIRECTIVE · P2</h1><span id="conn" class="connection">Ожидание</span></div>
<section id="pair" class="card"><h2 class="gold">Телефонный пульт</h2><p>Введите восьмизначный PIN с монитора. Открывайте только адрес из вашей доверенной локальной сети.</p><div class="row"><input id="pin" inputmode="numeric" pattern="[0-9]{8}" maxlength="8" autocomplete="off" placeholder="00000000" aria-label="PIN"><button id="join" class="primary">Подключиться</button></div><p id="pairError" class="flash" role="status"></p><p class="muted">Игра идёт на компьютере. На телефоне только выбор клеток и действий, установка не нужна.</p></section>
<section id="game" hidden>
<div class="card"><div class="top"><strong id="map" class="gold">Карта</strong><button id="leave">Отключиться</button></div><div class="stats"><div><strong id="hp">—</strong><span id="hpLabel">Штаб</span></div><div><strong id="money">—</strong><span id="moneyLabel">Общая касса</span></div><div><strong id="wave">—</strong><span>Волна</span></div></div><p id="phase" class="muted"></p><p id="opponent" class="small gold" hidden></p><p id="status" class="status" role="status"></p></div>
<div class="card"><strong id="detail">Выбранная клетка</strong><p id="tower" class="muted"></p><div class="actions"><select id="action" aria-label="Действие"></select><button id="apply" class="primary">Выполнить</button><button id="ready" class="ready">Готов к волне</button></div><p id="last" class="muted" role="status"></p><p id="readyHint" class="small muted">P1 и P2 должны подтвердить готовность. После изменения плана подтверждение нужно повторить.</p></div>
<div class="card"><div class="top"><strong>Клетка <span id="cell" class="aqua">—</span></strong><span class="muted small">Башни и дороги с монитора</span></div><div class="split"><select id="col" aria-label="Столбец"></select><select id="row" aria-label="Строка"></select></div><button id="select" class="grow" style="width:100%;margin:7px 0">Выбрать клетку</button><div class="board-scroll"><div class="board" id="board" aria-label="Сетка карты"></div></div><p id="legend" class="muted small">Бирюзовая — ваша клетка, золотая — P1; коричневая дорога не застраивается. На узком экране можно прокручивать сетку или выбрать координаты выше.</p></div>
</section></main>
<script>
'use strict';
const byId=id=>document.getElementById(id);
let token='', state=null, busy=false, fresh=false, polling=false, version=0, timer=null, chosenAction='';
try{token=sessionStorage.getItem('ld-phone-token')||''}catch(_){}
const tiles=new Map();
for(let c=0;c<16;c++){const e=document.createElement('option');e.value=String.fromCharCode(97+c);e.textContent=String.fromCharCode(65+c);byId('col').append(e)}
for(let r=1;r<=9;r++){const e=document.createElement('option');e.value=String(r);e.textContent=String(r);byId('row').append(e)}
for(let row=1;row<=9;row++)for(let col=0;col<16;col++){
 const id=String.fromCharCode(97+col)+row, b=document.createElement('button');b.type='button';b.className='tile';b.textContent=id.toUpperCase();b.dataset.cell=id;b.addEventListener('click',()=>selectCell(id));byId('board').append(b);tiles.set(id,b);
}
function conn(text,offline=false){byId('conn').textContent=text;byId('conn').classList.toggle('offline',offline)}
function setToken(value){token=value;try{if(value)sessionStorage.setItem('ld-phone-token',value);else sessionStorage.removeItem('ld-phone-token')}catch(_){}}
function showPair(error=''){version++;setToken('');state=null;fresh=false;byId('pair').hidden=false;byId('game').hidden=true;byId('pairError').textContent=error;conn('Не подключён',true);controls()}
function controls(){const disabled=busy||!fresh||!state||!state.can_act;for(const id of ['select','col','row','action','apply'])byId(id).disabled=disabled;byId('apply').disabled=disabled||!byId('action').value;byId('ready').disabled=disabled||!state.ready_allowed;byId('leave').disabled=busy||!fresh;for(const b of tiles.values())b.disabled=disabled;byId('join').disabled=busy}
async function request(path,body=null,signal=null){
 const headers={};if(token)headers.Authorization='Bearer '+token;let options={cache:'no-store',headers,signal};
 if(body!==null){options.method='POST';headers['Content-Type']='application/json';options.body=JSON.stringify(body)}
 const r=await fetch(path,options);let result=await r.json();if(!r.ok){const e=new Error(result.error||'Ошибка соединения');e.code=r.status;throw e}return result;
}
function render(next){const oldCell=state?.p2?.slot;state=next;fresh=true;byId('pair').hidden=true;byId('game').hidden=false;conn('P2 подключён');
 const duel=state.mode==='duel';
 byId('map').textContent=(duel?'Дуэль · ':'')+state.map_name;byId('hpLabel').textContent=duel?'Ваш штаб P2':'Штаб';byId('moneyLabel').textContent=duel?'Касса P2':'Общая касса';
 byId('hp').textContent=Math.ceil(state.base_hp)+'/15';byId('money').textContent=state.money;byId('wave').textContent=state.wave+'/'+state.wave_limit;
 const opponent=byId('opponent');opponent.hidden=!duel;
 if(duel){const rival=state.opponent||{};opponent.textContent='P1 · штаб '+Math.ceil(rival.base_hp||0)+'/15 · касса '+(rival.money??'—')+' · волна '+(rival.wave??'—');}
 byId('readyHint').textContent=duel?'Своя карта и касса. Оба подтверждают следующую волну; изменения плана сбрасывают готовность.':'P1 и P2 должны подтвердить готовность. После изменения плана подтверждение нужно повторить.';
 byId('legend').textContent=duel?'Ваша карта P2: бирюзовая — выбранная клетка. Коричневые дороги не застраиваются; карта P1 отдельно на мониторе. Сетку можно прокрутить.':'Бирюзовая — ваша клетка, золотая — P1; коричневая дорога не застраивается. На узком экране можно прокручивать сетку или выбрать координаты выше.';

 let phase=state.ended?'Бой завершён':state.paused?'На паузе':state.wave_active?'Идёт волна':'Подготовка';
 if(duel&&!state.paused&&!state.result){if(state.ended&&!state.opponent?.ended)phase='Ваша оборона завершена · ждём P1';else if(!state.wave_active&&state.opponent?.wave_active)phase='Ваша волна пройдена · P1 ещё играет';else if(state.wave_active&&!state.opponent?.wave_active)phase='Ваша волна идёт · P1 завершил';}
 byId('phase').textContent=phase+' · P1 '+(state.p1.ready?'готов':'ожидает')+' · P2 '+(state.p2.ready?'готов':'ожидает');
 byId('status').textContent=(duel&&state.result?state.result+' · ':'')+(state.message||'');
 const chosen=state.p2.slot||'';byId('cell').textContent=chosen.toUpperCase()||'—';
 if(oldCell!==chosen&&chosen.length===2){byId('col').value=chosen[0];byId('row').value=chosen[1];chosenAction=''}
 const occupied=new Map(state.towers.map(t=>[t.slot,t]));
 let selected=null;for(const cell of state.cells){const b=tiles.get(cell.id);if(!b)continue;if(cell.id===chosen)selected=cell;b.className='tile '+(cell.build?'':cell.reason==='На дороге'?'road':'obstacle');if(occupied.has(cell.id))b.classList.add('occupied');if(!duel&&cell.id===state.p1.slot)b.classList.add('p1');if(cell.id===chosen)b.classList.add('p2');b.setAttribute('aria-label',cell.id.toUpperCase()+' '+(cell.reason||'доступна')+(occupied.has(cell.id)?' · занята':''));b.setAttribute('aria-pressed',String(cell.id===chosen));}
 const t=occupied.get(chosen);byId('detail').textContent=chosen.toUpperCase()+' · '+(t?'Башня':selected?.reason||'Свободна');byId('tower').textContent=t?'Уровень '+t.level+' · прочность '+t.integrity+'/'+t.capacity:(selected?.build?'Выберите действие.':'Только поддержка.');
 const actions=state.actions, select=byId('action');const signature=JSON.stringify(actions);if(select.dataset.signature!==signature){select.replaceChildren();for(const a of actions){const e=document.createElement('option');e.value=a.id;e.textContent=a.label;select.append(e)}select.dataset.signature=signature;}
 const valid=actions.some(a=>a.id===chosenAction);if(!valid)chosenAction=actions.some(a=>a.id===state.p2.action_key)?state.p2.action_key:(actions[0]?.id||'');select.value=chosenAction;
 byId('ready').textContent=state.p2.ready?'Отменить готовность':'Готов к волне';controls();
}
async function refresh(){if(!token||busy||polling)return;polling=true;const generation=version;const ac=new AbortController();const timeout=setTimeout(()=>ac.abort(),2200);try{const next=await request('/api/state',null,ac.signal);if(generation===version&&!busy)render(next)}catch(e){if(generation!==version)return;if(e.code===401)showPair(e.message);else{fresh=false;conn('Связь потеряна',true);controls()}}finally{clearTimeout(timeout);polling=false}}
async function connect(){if(busy)return;const pin=byId('pin').value.trim();if(!/^[0-9]{8}$/.test(pin)){byId('pairError').textContent='Нужно восемь цифр';return}const ac=new AbortController();const timeout=setTimeout(()=>ac.abort(),3000);busy=true;controls();try{const result=await request('/api/pair',{pin},ac.signal);setToken(result.token);byId('pairError').textContent='';byId('pin').value='';render(result.state)}catch(e){byId('pairError').textContent=e.message}finally{clearTimeout(timeout);busy=false;controls()}}
async function send(path,payload){if(busy||!fresh||!state)return;busy=true;version++;controls();const epoch=state.plan_epoch,seq=state.next_seq;const ac=new AbortController();const timeout=setTimeout(()=>ac.abort(),2500);
 try{const response=await request(path,{...payload,epoch,seq},ac.signal);render(response.state);byId('last').textContent=(response.accepted?'✓ ':'✗ ')+response.message}
 catch(e){if(e.code===401)showPair(e.message);else{byId('last').textContent=e.name==='AbortError'?'Ответ потерян, сверяем состояние.':e.message;fresh=false;conn('Уточняем состояние',true)}}
 finally{clearTimeout(timeout);busy=false;controls();refresh()}
}
function selectCell(slot){send('/api/order',{command:{slot,action_key:'select'}})}
byId('join').addEventListener('click',connect);byId('pin').addEventListener('keydown',e=>{if(e.key==='Enter')connect()});
byId('select').addEventListener('click',()=>selectCell(byId('col').value+byId('row').value));
byId('action').addEventListener('change',()=>{chosenAction=byId('action').value});
byId('apply').addEventListener('click',()=>{if(state)send('/api/order',{command:{slot:state.p2.slot,action_key:byId('action').value}})});
byId('ready').addEventListener('click',()=>{if(state)send('/api/ready',{ready:!state.p2.ready})});
byId('leave').addEventListener('click',async()=>{if(busy)return;const ac=new AbortController();const timeout=setTimeout(()=>ac.abort(),3000);busy=true;controls();try{await request('/api/leave',{},ac.signal);showPair('Отключено. Для новой пары используйте новый PIN с монитора.')}catch(e){byId('last').textContent=e.message}finally{clearTimeout(timeout);busy=false;controls()}});
timer=setInterval(refresh,220);document.addEventListener('visibilitychange',()=>{if(!document.hidden)refresh()});
if(token){byId('pair').hidden=true;byId('game').hidden=false;conn('Восстанавливаем связь');refresh()}else showPair();
</script></body></html>"""

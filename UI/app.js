'use strict';
const $=s=>document.querySelector(s), $$=s=>[...document.querySelectorAll(s)];
const icons={
 decks:'M3 4h18v16H3z M9 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M19 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M12 8v8',
 help:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M9 9a3 3 0 1 1 4 2.8q-1 .4-1 2.2 M12 17h.01',
 close:'M6 6l12 12M6 18 18 6', plus:'M12 4v16 M4 12h16', list:'M4 6h16M4 12h16M4 18h10',
 file:'M3 19V5h7l2 3h9v11z M3 11h18',speaker:'M5 3h14v18H5z M15 14a3 3 0 1 1-6 0 3 3 0 1 1 6 0 M12 7h.01',
 headphones:'M3 17v-5a9 9 0 1 1 18 0v5 M3 14h5v7H5a2 2 0 0 1-2-2z M21 14h-5v7h3a2 2 0 0 0 2-2z',
 play:'M7 4v16l13-8Z',pause:'M8 5v14 M16 5v14',mark:'M6 21V4h13l-4 5 4 5H6',back:'M19 12H5l6-6 M5 12l6 6',
 refresh:'M20 6v5h-5 M20 11a8 8 0 1 0-1.6 6',external:'M13 4h7v7M20 4 9 15M10 5H4v15h15v-6',
 prev:'M6 5v14 M18 5v14L8 12Z',next:'M18 5v14 M6 5v14l10-7Z',toggle:'M4 5v14l9-7zM16 5v14M20 5v14'
};
function icon(key){return '<svg viewBox="0 0 24 24" fill="'+(key==='play'?'currentColor':'none')+'" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="'+(key==='pause'?4:1.75)+'"><path d="'+icons[key]+'"/></svg>'}
const windows=!!window.chrome?.webview;
function post(action,deck=0,value=0,route=false){
 const message={action,deck,value,route};
 if(windows)window.chrome.webview.postMessage(message);
 else window.webkit.messageHandlers.deck.postMessage(message);
}
if(windows){
 window.chrome.webview.addEventListener('message',e=>window.receive(e.data.event,e.data.data));
 $('#choice p:nth-of-type(2)').textContent='Для веб-плееров выберите DDJ-400 в настройках звука Windows. Убавьте MASTER LEVEL. Системный выход остаётся выбранным и после закрытия приложения.';
 $('#keep').textContent='Оставить текущий выход';
 $('#go').textContent='Настроить звук Windows';
}
let state,pending,timeout,lastIndex=-1,dragging=null;
const names=["","Яндекс Музыка","Apple Music","SoundCloud"], localTitle=["Дека A","Дека B"];
const waves=[[],[]], buttons=$$('nav button');
const range=(key,k,min,max,start,title)=>'<input class="'+(k?'right':'left')+'" type="range" min="'+min+'" max="'+max+'" step=".001" value="'+start+'" aria-label="'+title+' '+(k?'B':'A')+'" title="'+title+'" data-control="'+key+'" data-deck="'+k+'">';
for(const k of [0,1]){
 const root=$('#d'+k),letter=k?'B':'A';
 root.innerHTML='<div class="deckTop"><div class="letter">'+letter+'</div><div class="titles"><div class="name">Дека '+letter+'</div><div class="meta">Нет трека</div></div><button class="file plain" data-action="pick" title="Открыть файл"><i data-icon="file"></i></button></div>'+
 '<div class="platter"><div class="record"><div class="label"></div><div class="spin"></div></div></div>'+
 '<div class="readout"><span class="clock">00:00</span><span class="duration">/ 00:00</span><span class="tempo">0.0%</span></div>'+
 '<div class="wave" title="Перейти к позиции"><canvas></canvas><div class="line"></div></div>'+
 '<div class="playrow"><button class="choose" data-action="pick"><i data-icon="plus"></i>Выбрать трек</button><button class="mark" data-action="mark" title="Поставить метку · SHIFT + CUE" hidden><i data-icon="mark"></i></button><button class="cue" data-action="cue" title="Вернуться к метке" hidden>CUE</button><button class="play" data-action="play" hidden></button></div>'+
 '<div class="speed"><span>−10%</span>'+range('speed',k,.9,1.1,1,'Скорость')+'<span>+10%</span></div>';
 root.insertAdjacentHTML('beforeend','<section class="live" hidden><div class="livelevel"><b></b><span></span></div><div class="livebar"><button class="liveopen">Открыть</button><button class="drop">Снять</button><button class="play liveplay"></button></div><div class="livehint">Громкость · без CUE и темпа</div></section>');
 root.querySelector('.liveopen').onclick=()=>post('mode',0,state.decks[k].service);
 root.querySelector('.drop').onclick=()=>post('unbind',k);
 root.querySelector('.liveplay').onclick=()=>post('play',k);
 root.querySelectorAll('[data-action]').forEach(b=>b.onclick=()=>post(b.dataset.action,k));
 const wave=root.querySelector('.wave');
 wave.onclick=e=>{if(waves[k].length)post('seek',k,(e.clientX-wave.getBoundingClientRect().left)/wave.clientWidth);else post('pick',k)};
 $('.channels').insertAdjacentHTML('beforeend','<div class="channel '+(k?'right':'left')+'"><div class="rail"><div class="vertical">'+range('volume',k,0,1,1,'Фейдер')+'</div><div class="meter"><b></b></div></div><button class="pfl" title="В наушники до фейдера"><i data-icon="headphones"></i>CUE</button></div>');
}
for(const [key,name] of [['trim','TRIM'],['high','HI'],['mid','MID'],['low','LOW']]){
 $('#eq').insertAdjacentHTML('beforeend','<div class="row">'+range(key,0,0,2,1,name)+'<label>'+name+'</label>'+range(key,1,0,2,1,name)+'</div>');
}
$$('[data-icon]').forEach(i=>i.innerHTML=icon(i.dataset.icon));
$$('.pfl').forEach((el,k)=>el.onclick=()=>post('phones',k));
function paint(el,v){
 if(el!==dragging)el.value=v;
 el.style.setProperty('--level',((+el.value-el.min)/(el.max-el.min)*100)+'%');
}
$$('input').forEach(el=>{
 const key=el.dataset.control||'cross',k=Number(el.dataset.deck||0);
 el.onpointerdown=()=>dragging=el;
 el.oninput=()=>{paint(el,el.value);post(key,k,+el.value)};
 el.ondblclick=()=>{el.value=el.defaultValue;el.oninput()};
});
window.onpointerup=window.onpointercancel=()=>dragging=null;
function time(t){return [Math.floor(t/60),Math.floor(t%60)].map(n=>String(n).padStart(2,'0')).join(':')}
function draw(k){
 if(!state||!waves[k].length||state.mode||state.decks[k].service)return;
 const root=$('#d'+k),c=root.querySelector('canvas'),d=state.decks[k];
 const ratio=window.devicePixelRatio||1,w=c.clientWidth,h=c.clientHeight;
 if(!w||!h)return;
 c.width=w*ratio;c.height=h*ratio;
 const ctx=c.getContext('2d');ctx.scale(ratio,ratio);
 const cursor=d.pos/(d.duration||1)*w;
 for(let x=0;x<w;x+=2.5){
    const sample=waves[k][Math.floor(x/w*waves[k].length)];
    ctx.fillStyle=x<cursor?'#666d78':k?'#ffa779':'#76edc2';
    const a=Math.max(1,sample/100*(h*.44));
    ctx.fillRect(x,h/2-a,1.7,a*2);
 }
 ctx.fillStyle='#fff';ctx.fillRect(cursor-1,0,2,h);
 ctx.fillStyle='#ffe696';ctx.fillRect(d.cue/(d.duration||1)*w,0,2,11);
}
function resize(){
 $$('.vertical').forEach(p=>p.querySelector('input').style.width=p.clientHeight+'px');
 draw(0);draw(1);
}
window.onresize=resize;resize();
function display(s){
 const changed=!state||s.mode!==state.mode;
 state=s;
 if(changed){
  $('main').hidden=!!s.mode;$('#web').hidden=!s.mode;
  document.body.classList.toggle('streaming',!!s.mode);
  buttons.forEach((b,i)=>b.classList.toggle('active',i===s.mode));
  $('#native').hidden=windows||s.mode!==2;
  if(!s.mode)resize();
 }
 $('#device').classList.toggle('online',s.audio);
 $('#device').title=s.audio?'Аудиоинтерфейс подключён':'Подключите DDJ-400 по USB';
 $('#midi').classList.toggle('on',s.midi);
 const pinned=s.decks.some(d=>d.service);
 buttons.forEach((b,i)=>{
  const k=s.decks.findIndex(d=>d.service===i);
  if(i && k>=0)b.dataset.slot=k?'B':'A';else delete b.dataset.slot;
  b.classList.toggle('liveNow',!!(i && k>=0 && s.decks[k].playing));
 });
 if(s.mode){
  $('#back').disabled=!s.canGoBack;
  $$('[data-bind]').forEach((b,k)=>{
    const current=s.decks[k].service===s.mode;
    const letter=k?'B':'A';
    b.classList.toggle('bound',current);
    b.textContent=current?'Снять '+letter:'LOAD '+letter;
    b.disabled=!current && (!!s.decks[k].service || s.decks[1-k].service===s.mode);
    b.title=current?'Поставить на паузу и снять с деки':b.disabled?'Сначала снимите назначение на вкладке «Деки»':'Назначить плеер на '+letter;
  });
  $('#host').textContent=s.host||(s.waiting?'Загрузка…':'Плеер');
  $('#route').classList.toggle('routed',s.routed);
  $('#route').disabled=!s.audio||(s.routed&&!s.restore);
  $('#route').textContent=s.routed?(s.restore?'DDJ-400 · Вернуть выход':'Выход DDJ-400'):'На DDJ-400';
  if(windows){
    $('#route').disabled=false;
    $('#route').textContent=s.routed?'DDJ-400 · Звук Windows':'Звук Windows';
  }
  return;
 }
 $('#webRoute').hidden=!pinned;
 $('#webRoute').disabled=!s.audio||(s.routed&&!s.restore);
 $('#webRoute').textContent=s.routed?(s.restore?'Веб · DDJ-400 · Вернуть выход':'Веб · DDJ-400'):'Веб · На DDJ-400';
 if(windows){
   $('#webRoute').disabled=false;
   $('#webRoute').textContent=s.routed?'Веб · DDJ-400':'Звук Windows';
   $('#phonesLabel').lastChild.textContent=s.cueAvailable?'Наушники · 3–4':'CUE недоступен';
   $('#testCue').disabled=!s.cueAvailable;
   $('#testMaster').disabled=!s.audio;
   $('#check').disabled=!s.audio;
   $('#check').title=s.audio?'Проверить выходы без музыки':'Нужен подключённый DDJ-400';
   $('#sampleRate').textContent=s.audio?(s.sampleRate/1000).toLocaleString('ru')+' кГц':'WASAPI';
 }
 $('#signal').textContent=s.midi?'MIDI · '+s.events:'MIDI не подключён';
 $('#audio').innerHTML='<i>'+icon('speaker')+'</i>'+(s.audio?'MASTER · RCA 1–2':s.error?'Ошибка аудио '+s.error:'Подключите DDJ-400 по USB');
 if(s.selected!==lastIndex){
  lastIndex=s.selected;
  $$('.track').forEach((el,i)=>el.classList.toggle('sel',i===lastIndex));
  $('.track.sel')?.scrollIntoView({block:'nearest'});
 }
 paint($('#cross'),s.cross);
 s.decks.forEach((d,k)=>{
    const root=$('#d'+k),q=x=>root.querySelector(x);
    const live=!!d.service,m=d.stream;
    const pos=live?m.position||0:d.pos,total=live?m.duration||0:d.duration;
    q('.clock').textContent=time(pos);q('.duration').textContent='/ '+(live&&!total?'—:—':time(total));
    root.classList.toggle('isLive',live);
    q('.live').hidden=!live;
    q('.name').textContent=live?(m.title||names[d.service]):localTitle[k];
    q('.name').title=q('.name').textContent;
    q('.file').hidden=live;
    q('.spin').style.transform='rotate('+(pos*200)+'deg)';
    $$('.pfl')[k].disabled=live||(windows&&!s.cueAvailable);
    $$('.pfl')[k].classList.toggle('active',!live&&!!d.phones);
    $$('.meter b')[k].style.height=(100-d.peak/127*100)+'%';
    $$('input[data-deck="'+k+'"]').forEach(el=>{
       el.disabled=live&&el.dataset.control!=='volume';
       paint(el,d[el.dataset.control]);
    });
    if(live){
        q('.meta').textContent=[m.title?names[d.service]:'',m.artist,d.playing?'Играет':'Пауза'].filter(Boolean).join(' · ');
        q('.tempo').textContent='WEB';
        q('.livelevel b').style.width=m.supported?Math.round(d.gain*100)+'%':'0%';
        q('.livelevel span').textContent=m.supported?(m.base===0?'На сайте громкость 0%':'Уровень фейдера · '+Math.round(d.gain*100)+'%'):'Громкость на сайте';
        q('.liveplay').innerHTML='<i>'+icon(d.playing?'pause':'play')+'</i>'+(d.playing?'Пауза':'Играть');
        q('.livehint').textContent=m.supported?'Без темпа, EQ и отдельного CUE':'Проверьте плеер перед переходом';
        return;
    }
    const pitch=(d.speed-1)*100;
    q('.tempo').textContent=(pitch>.05?'+':'')+(Math.abs(pitch)<.05?0:pitch).toFixed(1)+'%';
    q('.meta').textContent=d.busy?'Чтение файла…':!d.duration?'Нет трека':d.playing?'Воспроизведение':'Пауза';
    q('.play').innerHTML='<i>'+icon(d.playing?'pause':'play')+'</i>'+(d.playing?'Пауза':'Играть');
    q('.choose').hidden=!!d.duration;
    q('.choose').disabled=d.busy;
    root.querySelectorAll('.mark,.playrow .play,.cue').forEach(b=>b.hidden=!d.duration);

    draw(k);
 });
}
window.receive=(event,data)=>{
 if(event==='state')display(data);
 if(event==='toast'){
  clearTimeout(timeout);$('#toast').textContent=data;$('#toast').hidden=false;
  timeout=setTimeout(()=>$('#toast').hidden=true,4200);
 }
 if(event==='loaded'){
  const root=$('#d'+data.deck);
  localTitle[data.deck]=data.title;root.querySelector('.name').textContent=data.title;root.querySelector('.name').title=data.title;
  root.querySelector('.wave').classList.add('loaded');waves[data.deck]=data.wave;
  draw(data.deck);
 }
 if(event==='tracks'){
  $('#count').textContent=data.length;$('#empty').hidden=!!data.length;
  const list=$('#tracks');list.replaceChildren();lastIndex=-1;
  data.forEach((name,i)=>{
    const row=document.createElement('div');row.className='track';
    row.innerHTML='<span class="index">'+String(i+1).padStart(2,'0')+'</span><div></div><button class="left">LOAD A</button><button class="right">LOAD B</button>';
    row.querySelector('div').textContent=name;
    row.onclick=()=>post('select',0,i);
    row.querySelectorAll('button').forEach((b,k)=>b.onclick=e=>{e.stopPropagation();post('select',0,i);post('load',k)});
    list.append(row);
  });
  if(state)display(state);
 }
};
function dialog(help){
 $('#mask').hidden=false;$('#choice').hidden=help!==false;$('#details').hidden=help!==true;$('#test').hidden=help!=='test';
 $('#close').focus();
}
function dismiss(){$('#mask').hidden=true}
$('#close').onclick=dismiss;$('#mask').onclick=e=>{if(e.target===$('#mask'))dismiss()};
window.onkeydown=e=>{if(e.key==='Escape')dismiss()};
buttons.forEach((b,i)=>b.onclick=()=>{
 if(!state||state.mode===i)return;
 if(state.mode||i===0||state.decks.some(d=>d.service)){post('mode',0,i);return}
 pending=i;$('#serviceName').textContent=b.textContent;$('#go').disabled=!windows&&!state.audio;dialog(false);
});
$('#go').onclick=()=>{dismiss();post('mode',0,pending,true)};
$('#keep').onclick=()=>{dismiss();post('mode',0,pending)};
$('#add').onclick=()=>post('pick',2);
$('#check').onclick=()=>dialog('test');
$('#testMaster').onclick=()=>post('check',0);
$('#testCue').onclick=()=>post('check',1);
$('#help').onclick=()=>state?.mode?post('help'):dialog(true);
for(const key of ['back','reload','native','browser','route'])$('#'+key).onclick=()=>post(key);
$$('[data-skip]').forEach(b=>b.onclick=()=>post('transport',0,+b.dataset.skip));
$$('[data-bind]').forEach((b,k)=>b.onclick=()=>post('bind',k));
$('#webRoute').onclick=()=>post('route');
post('ready');

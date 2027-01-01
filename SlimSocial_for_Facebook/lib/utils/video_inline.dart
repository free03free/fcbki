/// Plays a tapped video where it is in the page, so Facebook's swipeable video
/// player is never opened. A video with no playable source is left alone.
const String kInlineVideoScript = r'''
(function(){
  if(window.slimVideo) return;
  var S='video,[data-video-url]';
  function inside(e,x,y){
    var r=e.getBoundingClientRect();
    return x>=r.left && x<=r.right && y>=r.top && y<=r.bottom;
  }
  function find(x,y){
    var n=document.elementFromPoint(x,y);
    for(var i=0;n && i<9 && n!==document.body;i++,n=n.parentElement){
      if(n.matches(S)) return n;
      if(n.offsetHeight>innerHeight) break;
      var m=Array.from(n.querySelectorAll(S)).find(function(e){return inside(e,x,y);});
      if(m) return m;
    }
    return null;
  }
  function play(e){
    // An empty player cannot play: use the address held by its container.
    if(e.tagName==='VIDEO' && !(e.getAttribute('src')||e.currentSrc||e.srcObject||e.querySelector('source'))){
      e=e.closest('[data-video-url]')||e;
    }
    var v=e.tagName==='VIDEO'?e:e.querySelector('video[data-slim]');
    if(v && v.tagName==='VIDEO' && !(v.getAttribute('src')||v.currentSrc||v.srcObject||v.querySelector('source'))) return 'nosrc';
    if(!v){
      if(!e.getAttribute('data-video-url')) return 'nosrc';
      v=document.createElement('video');
      v.setAttribute('data-slim','1');
      v.src=e.getAttribute('data-video-url');
      v.style.cssText='position:absolute;left:0;top:0;width:100%;height:100%;background:#000;z-index:9';
      if(getComputedStyle(e).position==='static') e.style.position='relative';
      e.appendChild(v);
    } else if(!v.paused){ v.pause(); return true; }
    document.querySelectorAll('video').forEach(function(o){if(o!==v) o.pause();});
    document.querySelectorAll('video[data-ok]').forEach(function(o){o.removeAttribute('data-ok');});
    v.setAttribute('data-ok','1');
    v.loop=false; v.muted=false; v.setAttribute('playsinline','');
    var p=v.play(); if(p) p.catch(function(){});
    return true;
  }
  // true when a video was handled, 'nosrc' when it has nothing to play.
  function at(x,y){var e=find(x,y); return e?play(e):false;}
  function toggle(){
    var v=document.querySelector('video[data-ok]');
    if(!v) return;
    if(v.paused){var p=v.play(); if(p) p.catch(function(){});} else v.pause();
  }
  function seek(s){
    var v=document.querySelector('video[data-ok]');
    if(!v) return;
    var t=Math.max(0,v.currentTime+s);
    v.currentTime=isFinite(v.duration)?Math.min(t,v.duration):t;
  }
  function to(t){
    var v=document.querySelector('video[data-ok]');
    if(v) v.currentTime=t;
  }
  function pos(){
    var v=document.querySelector('video[data-ok]');
    return v?v.currentTime+','+v.duration:'';
  }
  // Full screen without Facebook's player or any controls: the tapped video is
  // lifted to the top layer where it is, so the page itself does not change.
  var big=null, old='';
  function full(){
    var v=document.querySelector('video[data-ok]');
    if(!v || !v.showPopover) return '';
    try{
      small();
      old=v.style.cssText;
      v.setAttribute('popover','manual');
      v.showPopover();
      big=v;
      turn(false);
    }catch(e){big=null;v.removeAttribute('popover');return '';}
    return v.videoWidth>v.videoHeight?'wide':'tall';
  }
  // Sideways is the video rotated a quarter turn, its sides swapped.
  function turn(side){
    if(!big) return;
    big.style.cssText='position:fixed;inset:auto;left:50%;top:50%;margin:0;padding:0;border:0;max-width:none;max-height:none;object-fit:contain;background:#000;'+
      'width:'+(side?'100vh':'100vw')+';height:'+(side?'100vw':'100vh')+';'+
      'transform:translate(-50%,-50%)'+(side?' rotate(90deg)':'');
  }
  function small(){
    var v=big; big=null;
    if(!v) return;
    try{v.hidePopover();}catch(e){}
    v.removeAttribute('popover');
    v.style.cssText=old;
    // Bring the same video back into view.
    setTimeout(function(){v.scrollIntoView({block:'center'});},600);
  }
  function stop(){
    small();
    document.querySelectorAll('video').forEach(function(v){v.removeAttribute('data-ok'); v.pause();});
  }
  // Kid mode: only a video the child tapped may play.
  var strictOn=false;
  function strict(){
    if(strictOn) return;
    strictOn=true;
    document.addEventListener('play',function(e){
      if(!e.target.hasAttribute('data-ok')) e.target.pause();
    },true);
    document.querySelectorAll('video:not([data-ok])').forEach(function(v){v.pause();});
  }
  // In an opened grid a video is only a picture until Facebook is clicked.
  // open() passes that one click on; adopt() takes the video it brings.
  var before='';
  function screens(){
    return history.length+'|'+location.href+'|'+Array.from(document.querySelectorAll('[data-screen-id]'))
      .map(function(e){return e.getAttribute('data-screen-id');}).join();
  }
  // Only a video carries the round play sign: a small square element in the
  // middle of the picture. A photo has none and is never clicked.
  function playSign(n){
    var c=n.getBoundingClientRect();
    return Array.from(n.parentElement.querySelectorAll('*')).some(function(e){
      var r=e.getBoundingClientRect();
      return e!==n && r.width>=30 && r.width<=100 && Math.abs(r.width-r.height)<=8 &&
        Math.abs(r.left+r.width/2-c.left-c.width/2)<=20 &&
        Math.abs(r.top+r.height/2-c.top-c.height/2)<=20;
    });
  }
  function open(x,y){
    var n=document.elementFromPoint(x,y);
    n=n&&n.closest('[data-mcomponent="ServerImageArea"][data-action-id]');
    if(!n || !playSign(n)) return false;
    before=screens();
    n.click();
    return true;
  }
  function adopt(){
    var best=null, area=0;
    document.querySelectorAll('video').forEach(function(v){
      var r=v.getBoundingClientRect();
      var w=Math.min(r.right,innerWidth)-Math.max(r.left,0);
      var h=Math.min(r.bottom,innerHeight)-Math.max(r.top,0);
      if(w>0 && h>0 && w*h>area && (v.getAttribute('src')||v.currentSrc||v.srcObject||v.querySelector('source'))){best=v;area=w*h;}
    });
    if(!best) return false;
    best.setAttribute('data-ok','1');
    best.loop=false; best.muted=false; best.setAttribute('playsinline','');
    var p=best.play(); if(p) p.catch(function(){});
    return true;
  }
  // Leaves whatever the click opened, and nothing if it opened nothing.
  function leave(){ if(before && screens()!==before) history.back(); before=''; }
  window.slimVideo={open:open,adopt:adopt,leave:leave,at:at,full:full,turn:turn,small:small,toggle:toggle,seek:seek,to:to,pos:pos,stop:stop,strict:strict};
  document.addEventListener('click',function(ev){
    // An unplayable one is left to the page itself.
    if(at(ev.clientX,ev.clientY)===true){ev.preventDefault();ev.stopImmediatePropagation();}
  },true);
  // Stops Facebook moving on to the next video.
  document.addEventListener('ended',function(ev){ev.stopImmediatePropagation();},true);
})();
''';

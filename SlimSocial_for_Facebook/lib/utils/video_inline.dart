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
  window.slimVideo={at:at,full:full,turn:turn,small:small,toggle:toggle,stop:stop,strict:strict};
  document.addEventListener('click',function(ev){
    // An unplayable one is left to the page itself.
    if(at(ev.clientX,ev.clientY)===true){ev.preventDefault();ev.stopImmediatePropagation();}
  },true);
  // Stops Facebook moving on to the next video.
  document.addEventListener('ended',function(ev){ev.stopImmediatePropagation();},true);
})();
''';

/// Hiding a group's buttons leaves their boxes and lines behind. This folds
/// away the empty rows just under the group's name, and brings a row back if
/// content shows up in it later.
const String kCollapseEmptyScript = r'''
(function(){
  if(window.slimNoGaps) return;
  window.slimNoGaps=true;
  var done=[];
  function empty(e){
    var t=(e.innerText||'').replace(/[\s\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF·•.…]|[\uDB80-\uDBFF][\uDC00-\uDFFF]/g,'');
    if(t || e.matches('video,input,textarea,img') || e.querySelector('video,input,textarea,[role="progressbar"]')) return false;
    // Small round pictures (the writer's own) do not count as content.
    return !Array.from(e.querySelectorAll('img')).some(function(i){return i.offsetWidth>60;});
  }
  function run(){
    done.forEach(function(d){
      d.e.style.removeProperty('display');
      if(d.h!==null) d.e.setAttribute('data-actual-height',d.h);
    });
    done=[];
    if(!/^\/groups\/(?!feed)[^\/]+/.test(location.pathname)) return;
    var name=Array.from(document.querySelectorAll('span,div')).find(function(e){
      return !e.children.length && e.offsetParent &&
        /(مجموعة (عامة|خاصة)|(public|private) group)/i.test(e.textContent);
    });
    if(!name) return;
    var from=name.getBoundingClientRect().bottom;
    Array.from(document.querySelectorAll('div')).filter(function(e){
      var r=e.getBoundingClientRect();
      return r.width>=innerWidth*0.9 && r.height>=4 && r.height<=300 &&
        r.top>=from && r.top-from<500 && empty(e);
    }).forEach(function(e){
      if(done.some(function(d){return d.e.contains(e);})) return;
      var h=e.getAttribute('data-actual-height');
      done.push({e:e,h:h});
      if(h!==null) e.setAttribute('data-actual-height','0');
    });
    done.forEach(function(d){d.e.style.setProperty('display','none','important');});
  }
  var timer;
  function later(){ if(!timer) timer=setTimeout(function(){timer=0;run();},400); }
  new MutationObserver(later).observe(document.documentElement,{childList:true,subtree:true});
  later();
  setTimeout(later,2000);
})();
''';

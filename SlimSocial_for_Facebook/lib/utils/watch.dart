/// One rule for every script that re-checks the page as it changes, to spare
/// the battery: at most one pass per `gap` milliseconds (the first change is
/// still answered quickly), none while the page is not showing, and one pass
/// when it shows again.
const String kWatchScript = r'''
window.slimWatch||(window.slimWatch=function(run,gap,options){
  var timer=0,last=0,missed=false;
  function asleep(){return window.slimAsleep||document.hidden;}
  // What is on screen stays put: a pass that hides something above it would
  // otherwise pull the page under the reader's finger.
  function pins(){
    return [0.5,0.75,0.25].map(function(at){
      var n=document.elementFromPoint&&document.elementFromPoint(innerWidth/2,innerHeight*at);
      return n&&{n:n,y:n.getBoundingClientRect().top};
    }).filter(Boolean);
  }
  function hold(before){
    for(var i=0;i<before.length;i++){
      var n=before[i].n;
      if(!n.isConnected || !n.getClientRects().length) continue;
      // Nothing moved, or the browser has already made up for it.
      var d=n.getBoundingClientRect().top-before[i].y;
      if(Math.abs(d)<1) return;
      for(var s=n.parentElement;s && s!==document.body && s!==document.documentElement;s=s.parentElement)
        if(s.scrollHeight>s.clientHeight+5 && /auto|scroll/.test(getComputedStyle(s).overflowY)) break;
      if(!s || s===document.body || s===document.documentElement) s=document.scrollingElement;
      // At the very top there is nothing above to make up for.
      if(s.scrollTop>0) s.scrollTop+=d;
      return;
    }
  }
  function go(){
    timer=0; if(asleep()){missed=true;return;} last=Date.now();
    var before=pins(); run(); hold(before);
  }
  function later(){
    if(asleep()){missed=true;return;}
    if(!timer) timer=setTimeout(go,Math.max(50,last+gap-Date.now()));
  }
  function wake(){ if(missed){missed=false;later();} }
  new MutationObserver(later).observe(document.documentElement,options||{childList:true,subtree:true});
  document.addEventListener('visibilitychange',wake);
  window.addEventListener('slimwake',wake);
  return later;
});
''';

/// Puts a page to sleep (nothing re-checked, no video playing) or wakes it.
String sleepScript({required bool asleep}) => asleep
    ? "window.slimAsleep=true;document.querySelectorAll('video').forEach(function(v){v.pause();});"
    : "window.slimAsleep=false;window.dispatchEvent(new Event('slimwake'));";

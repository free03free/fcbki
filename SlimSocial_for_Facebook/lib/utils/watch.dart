/// One rule for every script that re-checks the page as it changes, to spare
/// the battery: at most one pass per `gap` milliseconds (the first change is
/// still answered quickly), none while the page is not showing, and one pass
/// when it shows again.
const String kWatchScript = r'''
window.slimWatch||(window.slimWatch=function(run,gap,options){
  var timer=0,last=0,missed=false;
  function asleep(){return window.slimAsleep||document.hidden;}
  function go(){timer=0; if(asleep()){missed=true;return;} last=Date.now(); run();}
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

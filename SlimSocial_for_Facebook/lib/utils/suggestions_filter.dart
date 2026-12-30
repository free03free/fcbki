/// Hides Facebook's "suggested for you" group blocks, and keeps hiding them
/// as more of the page loads.
const String kHideSuggestionsKey = 'hide_suggestions';

const String kHideSuggestionsScript = r'''
(function(){
  if(window.slimNoSuggest) return;
  window.slimNoSuggest=true;
  var L=['اقتراحات قد تعجبك','استكشاف المزيد من المجموعات','استكشاف مزيد من المجموعات',
    'suggested for you','suggestions you may like','explore more groups','discover more groups'];
  function clean(t){
    return t.replace(/[\u064B-\u065F\u0670\u0640\u200E\u200F\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'')
      .replace(/[\uDB80-\uDBFF][\uDC00-\uDFFF]/g,'').trim().toLowerCase();
  }
  function hide(n){
    // Climb to the whole block: stop before the feed itself.
    var max=window.innerHeight*1.2;
    while(n.parentElement && n.parentElement!==document.body &&
          n.parentElement.getAttribute('data-type')!=='vscroller' &&
          n.parentElement.offsetHeight<=max) n=n.parentElement;
    if(n.offsetHeight>max) return;
    if(n.hasAttribute('data-actual-height')) n.setAttribute('data-actual-height','0');
    n.style.setProperty('display','none','important');
  }
  function run(){
    document.querySelectorAll('span,div').forEach(function(e){
      if(e.children.length || !e.offsetParent) return;
      var t=e.textContent;
      if(t.length<60 && L.indexOf(clean(t))>=0) hide(e);
    });
  }
  var timer;
  new MutationObserver(function(){
    if(timer) return;
    timer=setTimeout(function(){timer=0;run();},300);
  }).observe(document.documentElement,{childList:true,subtree:true});
  run();
})();
''';

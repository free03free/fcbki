import 'dart:convert';

import 'package:slimsocial_for_facebook/screens/control_center_page.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';

bool _noStories() =>
    CustomCss.hideStoriesCss.isEnabled() || isHidden('stories');

bool _noReels() => CustomCss.hideReelsCss.isEnabled();

/// Whether [path] opens a story or reel viewer that is switched off.
bool isBlockedViewer(String path) =>
    (_noStories() && RegExp(r'^/stories(/|$)').hasMatch(path)) ||
    (_noReels() && RegExp(r'^/reels?(/|$)').hasMatch(path));

/// Removes the whole stories tray and reels rows, not only their pictures, so
/// nothing is left to tap. Null when both options are off.
String? storiesBlockScript(String home) {
  final stories = _noStories();
  final reels = _noReels();
  if (!stories && !reels) return null;
  return '''
(function(){
  if(window.slimStories) return;
  window.slimStories=true;
  var stories=$stories, reels=$reels, home=${jsonEncode(home)};
  function off(n){
    if(n.hasAttribute('data-actual-height')) n.setAttribute('data-actual-height','0');
    n.style.setProperty('display','none','important');
  }
  // The feed row that holds [e]; never a header or tab bar.
  function row(e){
    var n=e;
    while(n.parentElement && n.parentElement!==document.body &&
          n.parentElement.getAttribute('data-type')!=='vscroller' &&
          n.parentElement.offsetHeight<=innerHeight*0.8) n=n.parentElement;
    if(!n.querySelector('[role="tablist"],[role="tab"],[role="navigation"],input')) off(n);
  }
  function run(){
    if((stories && /^\\/stories(\\/|\$)/.test(location.pathname)) ||
       (reels && /^\\/reels?(\\/|\$)/.test(location.pathname))){
      location.replace(home); return;
    }
    if(reels) document.querySelectorAll('[data-is-reels="true"]').forEach(function(e){
      off(e.closest('div[data-tracking-duration-id]')||e);
    });
    document.querySelectorAll('span,div,[aria-label]').forEach(function(e){
      var a=(e.getAttribute('aria-label')||'').trim();
      var t=e.children.length?'':e.textContent.trim();
      if(stories && /^(إنشاء قصة|create story)/i.test(t||a)) row(e);
      if(reels && /^(reels|ريلز|مقاطع ريلز)\$/i.test(t||a) &&
         !e.closest('[role="tablist"],[role="tab"],[role="navigation"],div[data-tracking-duration-id]')) row(e);
    });
  }
  var timer;
  new MutationObserver(function(){
    if(!timer) timer=setTimeout(function(){timer=0;run();},50);
  }).observe(document.documentElement,{childList:true,subtree:true});
  setInterval(run,1000);
  run();
})();
''';
}

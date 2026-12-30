import 'package:slimsocial_for_facebook/utils/css.dart';

/// Strict mode follows the existing "hide videos" switch.
bool videosBlocked() => CustomCss.hideVideosCss.isEnabled();

/// Refuses every play() on a video and strips its source, so nothing can be
/// heard even from a player CSS has already hidden.
const String kBlockVideosScript = r'''
(function(){
  if(window.slimNoVideo) return;
  window.slimNoVideo=true;
  function kill(v){
    v.muted=true; v.autoplay=false; v.pause();
    if(v.getAttribute('src')||v.srcObject||v.querySelector('source')){
      v.srcObject=null; v.removeAttribute('src');
      v.querySelectorAll('source').forEach(function(s){s.remove();});
      v.load();
    }
    v.style.setProperty('display','none','important');
  }
  var play=HTMLMediaElement.prototype.play;
  HTMLMediaElement.prototype.play=function(){
    if(this instanceof HTMLVideoElement){
      kill(this);
      return Promise.reject(new DOMException('blocked','NotAllowedError'));
    }
    return play.apply(this,arguments);
  };
  ['play','playing','loadstart','loadedmetadata','volumechange'].forEach(function(n){
    document.addEventListener(n,function(e){
      if(e.target instanceof HTMLVideoElement) kill(e.target);
    },true);
  });
  function sweep(){document.querySelectorAll('video').forEach(kill);}
  new MutationObserver(sweep).observe(document,{childList:true,subtree:true});
  sweep();
})();
''';

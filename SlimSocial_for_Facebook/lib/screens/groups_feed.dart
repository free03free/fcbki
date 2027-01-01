import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';

const kGroupsFeedKey = 'show_groups_feed';

/// Facebook's own posts of all the groups the account has joined.
const kGroupsFeedUrl = 'https://m.facebook.com/groups/feed/';

/// Off until turned on in settings. It also stays hidden while only the saved
/// groups and pages are allowed, as this feed shows every joined group.
bool get groupsFeedEnabled =>
    (sp.getBool(kGroupsFeedKey) ?? false) &&
    !(sp.getBool('kid_only_saved') ?? false);

/// Opens it in the scroll-only screen: no like or comment can be tapped, and
/// the hiding filters still apply.
Future<void> openGroupsFeed(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'kid'),
        builder: (_) => const KidPage(url: kGroupsFeedUrl),
      ),
    );

/// The page opens on "your groups", so its "posts" tab is pressed for the
/// reader. Tries for a few seconds, as the tabs are drawn late.
const kOpenPostsTabScript = r'''
(function(){
  if(window.slimPostsTab) return;
  window.slimPostsTab=true;
  var tries=0, timer=setInterval(function(){
    if(++tries>20) return clearInterval(timer);
    var label=Array.from(document.querySelectorAll('span,div')).find(function(e){
      return !e.children.length && /^(المنشورات|posts)$/i.test(
        e.textContent.replace(/[\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').trim());
    });
    if(!label) return;
    clearInterval(timer);
    (label.closest('[role="tab"],[role="button"],a')||label).click();
  },500);
})();
''';

/// True when the home feed is showing: it has the same address as the posts
/// tab, so it is known by its story and new post boxes.
const kIsHomeFeedScript = r'''
(function(){
  var re=/^(إنشاء قصة|create story|بم تفكر|what's on your mind)/i;
  return Array.from(document.querySelectorAll('[aria-label],span,div')).some(function(e){
    var a=e.getAttribute('aria-label') || (e.children.length?'':e.textContent);
    return re.test(a.replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').replace(/’/g,"'").trim());
  });
})()
''';

/// The addresses of the groups screen and its tabs, not of any single group.
bool isGroupsFeedPath(String path) =>
    RegExp(r'^/groups(/feed|/posts)?/?$').hasMatch(path);

/// Removes what only invites a tap on the posts screen: the page's own header
/// and tabs, like / comment / share with their counts, "..." and "x".
const kCleanPostsScript = r'''
(function(){
  if(window.slimCleanPosts) return;
  window.slimCleanPosts=true;
  function clean(s){
    return (s||'').replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]|[\uDB80-\uDBFF][\uDC00-\uDFFF]/g,'').trim();
  }
  function off(n){n.style.setProperty('display','none','important');}
  // The line holding [e], never a post or the list itself.
  function row(e,max){
    while(e.parentElement && e.parentElement!==document.body &&
          e.parentElement.getAttribute('data-type')!=='vscroller' &&
          e.parentElement.offsetHeight<=max) e=e.parentElement;
    off(e);
  }
  var react=/^(أعجبني|إعجاب|تعليق|التعليق|مشاركة|like|comment|share)($|[ ,،.])/i;
  var count=/^[0-9٠-٩.,٫]+\s*(ألف|مليون|K|M)?\s*(تعليق|تعليقا|تعليقات|مشاركة|مشاركات|comments?|shares?)$/i;
  var close=/^(إغلاق|إخفاء|المزيد$|خيارات|بحث|البحث|إنشاء|رجوع|close|hide|more$|more options|search|create|back)/i;
  // The tall grey strip left between posts, holding nothing but an "x" or
  // nothing at all: shrunk to a thin divider.
  function strips(){
    document.querySelectorAll('[data-type="vscroller"] div').forEach(function(e){
      var h=e.offsetHeight;
      if(h<30 || h>80 || e.offsetWidth<innerWidth*0.9) return;
      if(!/^[×✕✖.…⋯]*$/.test(clean(e.textContent))) return;
      if(e.querySelector('video,input,[role="progressbar"]')) return;
      if(Array.from(e.querySelectorAll('img')).some(function(i){return i.offsetWidth>40;})) return;
      ['height','min-height','max-height'].forEach(function(k){e.style.setProperty(k,'8px','important');});
      e.style.setProperty('padding','0','important');
      e.style.setProperty('overflow','hidden','important');
      Array.from(e.children).forEach(off);
      if(e.hasAttribute('data-actual-height')) e.setAttribute('data-actual-height','8');
    });
  }
  function run(){
    // An open photo keeps its own close button, or "back" loses the place.
    if(window.slimViewing) return;
    document.querySelectorAll('[role="button"],button,[aria-label]').forEach(function(e){
      if(!e.offsetParent) return;
      var a=clean(e.getAttribute('aria-label'));
      if(react.test(a) && e.offsetHeight<=70) return row(e,70);
      if(e.offsetWidth>130 || e.offsetHeight>60 || e.querySelector('img,video')) return;
      var t=clean(e.textContent);
      // A small button holding only an icon.
      if(close.test(a) || /^[.…•⋯·×✕]+$/.test(t) || (!t && e.textContent.trim())) off(e);
    });
    document.querySelectorAll('span,div').forEach(function(e){
      if(e.children.length || !e.offsetParent) return;
      var t=clean(e.textContent);
      if(count.test(t)) return row(e,45);
      if(/^(استكشاف|discover)$/i.test(t)) return row(e,70);
      if(/^(المجموعات|groups)$/i.test(t) && e.getBoundingClientRect().top<120) row(e,70);
    });
    strips();
  }
  var timer;
  new MutationObserver(function(){
    if(!timer) timer=setTimeout(function(){timer=0;run();},100);
  }).observe(document.documentElement,{childList:true,subtree:true});
  run();
})();
''';

/// True only on the groups screen, known by its own tabs. Its "posts" tab has
/// the address "/", the same as the home feed, so the address cannot tell.
const kIsGroupsScreenScript = r'''
(function(){
  var found={};
  document.querySelectorAll('span,div').forEach(function(e){
    if(e.children.length) return;
    var t=e.textContent.replace(/[\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').trim();
    if(/^(مجموعاتك|your groups)$/i.test(t)) found.mine=1;
    if(/^(استكشاف|discover)$/i.test(t)) found.discover=1;
  });
  return !!(found.mine && found.discover);
})()
''';

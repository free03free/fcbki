import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';

const kGroupsFeedKey = 'show_groups_feed';

/// Facebook's own posts of all the groups the account has joined.
const kGroupsFeedUrl = 'https://m.facebook.com/groups/feed/';

/// "My groups" opens straight on the posts instead of the saved list.
const kGroupsAsPostsKey = 'groups_as_posts';

bool get groupsOpenAsPosts => sp.getBool(kGroupsAsPostsKey) ?? false;

/// Off until turned on in settings. While only the saved groups and pages are
/// allowed it stays hidden, as this feed shows every joined group, unless the
/// reader made the posts their "my groups" screen: that is the one exception.
bool get groupsFeedEnabled =>
    groupsOpenAsPosts ||
    ((sp.getBool(kGroupsFeedKey) ?? false) &&
        !(sp.getBool('kid_only_saved') ?? false));

/// Opens it in the scroll-only screen: no like or comment can be tapped, and
/// the hiding filters still apply.
Future<void> openGroupsFeed(BuildContext context, {bool instant = false}) {
  const settings = RouteSettings(name: 'kid');
  const page = KidPage(url: kGroupsFeedUrl);
  final route = instant
        //without a transition the list never shows on the way to the posts
        ? PageRouteBuilder<void>(
            settings: settings,
            pageBuilder: (_, __, ___) => page,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          )
        : MaterialPageRoute<void>(settings: settings, builder: (_) => page);
  //as the "my groups" screen it keeps nothing behind it
  return groupsOpenAsPosts
      ? Navigator.of(context).pushAndRemoveUntil(route, (_) => false)
      : Navigator.of(context).push(route);
}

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

/// True while the "your groups" list is showing in place of the posts, known
/// by its headings. It passes for the groups screen, as it has the same tabs.
const kIsGroupsListScript = r'''
(function(){
  var re=/^(الأكثر زيارة|إنشاء مجموعة|المجموعات التي انضممت إليها|most visited|create (a |new )?group|groups you've joined)$/i;
  return Array.from(document.querySelectorAll('span,div,h2,h3')).some(function(e){
    return !e.children.length && e.textContent.length<50 &&
      re.test(e.textContent.replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').replace(/’/g,"'").trim()) &&
      e.getClientRects().length>0 && getComputedStyle(e).visibility!=='hidden';
  });
})()
''';

/// Presses the "posts" tab once more, for a first press that did not take.
const kPressPostsTabScript = r'''
(function(){
  var label=Array.from(document.querySelectorAll('span,div')).find(function(e){
    return !e.children.length && /^(المنشورات|posts)$/i.test(
      e.textContent.replace(/[\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').trim());
  });
  if(label) (label.closest('[role="tab"],[role="button"],a')||label).click();
})();
''';

/// How many looks in a row found "loading" on screen with nothing new arriving.
/// The third one scrolls up a little and back, to make the page ask again.
const kStallScript = r'''
(function(){
  var wait=Array.from(document.querySelectorAll('span,div')).find(function(e){
    if(e.children.length || !/^(جار\s*التحميل|loading)[.…\s]*$/i.test(
      e.textContent.replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]/g,'').trim())) return false;
    var r=e.getBoundingClientRect();
    return r.height>0 && r.bottom>0 && r.top<innerHeight;
  });
  if(!wait) return window.slimStall=0;
  var sc=wait.parentElement;
  while(sc && sc!==document.body && sc!==document.documentElement &&
        !(sc.scrollHeight>sc.clientHeight+5 && /auto|scroll/.test(getComputedStyle(sc).overflowY))) sc=sc.parentElement;
  if(!sc || sc===document.body || sc===document.documentElement) sc=document.scrollingElement;
  var now=sc.scrollHeight+':'+document.querySelectorAll('[data-tracking-duration-id]').length;
  if(now!==window.slimStallAt){window.slimStallAt=now; window.slimStall=0;}
  window.slimStall=(window.slimStall||0)+1;
  if(window.slimStall===3){
    var top=sc.scrollTop;
    sc.scrollTop=top-300;
    setTimeout(function(){sc.scrollTop=top;},400);
  }
  return window.slimStall;
})()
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

/// The page tells the app on this channel that the home feed appeared.
const kHomeSeenChannel = 'slimHomeSeen';

/// Blanks the page the moment the home feed's own boxes are put in it. An
/// observer runs before the next frame is drawn, so the feed is never seen.
/// The words must be the whole text, so a post that only starts with them
/// does not count.
const kHomeGuardScript = r'''
(function(){
  if(window.slimHomeGuard) return;
  window.slimHomeGuard=true;
  var re=/^(إنشاء قصة|create story|(بم|بماذا) تفكر(،? (يا )?[^ ]{1,20})?\s*[؟?]|what's on your mind(,? [^ ]{1,20})?\s*\?)$/i;
  var path=location.pathname, tripped=false;
  function home(e){
    var a=e.getAttribute('aria-label') || (e.children.length?'':e.textContent);
    if(!a || a.length>60) return false;
    return re.test(a.replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').replace(/’/g,"'").trim()) &&
      e.getClientRects().length>0;
  }
  function scan(n){
    if(n.nodeType!==1) return false;
    return home(n) || Array.prototype.some.call(n.querySelectorAll('[aria-label],span,div'),home);
  }
  function trip(){
    if(tripped) return;
    tripped=true;
    document.documentElement.style.setProperty('visibility','hidden','important');
    window.slimHomeSeen.postMessage('home');
  }
  // The groups list may be kept in the page and only shown again, which adds
  // nothing: it is looked for twice a second as well.
  var list=/^(الأكثر زيارة|إنشاء مجموعة|المجموعات التي انضممت إليها|most visited|create (a |new )?group|groups you've joined)$/i;
  setInterval(function(){
    if(tripped || window.slimViewing) return;
    var shown=Array.prototype.some.call(document.querySelectorAll('span,h2,h3,div:empty,div'),function(e){
      return !e.children.length && e.textContent.length<50 &&
        list.test(e.textContent.replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]/g,'').replace(/’/g,"'").trim()) &&
        e.getClientRects().length>0 && getComputedStyle(e).visibility!=='hidden';
    });
    if(shown) trip();
  },500);
  new MutationObserver(function(list){
    if(tripped) return;
    var found=false;
    // A change of address may only show what was already there.
    if(location.pathname!==path){path=location.pathname; found=scan(document.body);}
    for(var i=0;!found && i<list.length;i++)
      found=Array.prototype.some.call(list[i].addedNodes,scan);
    if(found) trip();
  }).observe(document.documentElement,{childList:true,subtree:true});
})();
''';

/// The addresses of the groups screen and its tabs, not of any single group.
bool isGroupsFeedPath(String path) =>
    RegExp(r'^/groups(/feed|/posts)?/?$').hasMatch(path);

/// Removes what only invites a tap on the posts screen: the page's own header
/// and tabs, like / comment / share with their counts, "..." and "x".
const kCleanPostsScript = '$kWatchScript' r'''
(function(){
  if(window.slimCleanPosts) return;
  window.slimCleanPosts=true;
  function clean(s){
    return (s||'').replace(/[\u064B-\u065F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]|[\uDB80-\uDBFF][\uDC00-\uDFFF]/g,'').trim();
  }
  function off(n){n.style.setProperty('display','none','important');}
  var look=window.slimPostsMark;
  if(look){
    var style=document.createElement('style');
    style.textContent='[data-slim-mark]{visibility:hidden!important;position:relative!important}'+
      '[data-slim-mark] *{visibility:hidden!important}'+
      '[data-slim-mark]::after{content:attr(data-slim-mark);visibility:visible;position:absolute;left:0;top:0;right:0;bottom:0;'+
      'display:flex;align-items:center;justify-content:center;font:bold 22px sans-serif;overflow:hidden;white-space:nowrap;'+
      'color:'+look.ink+';background:'+look.back+'}';
    (document.head||document.documentElement).appendChild(style);
  }
  // The line holding [e], never a post or the list itself.
  function row(e,max,marked){
    while(e.parentElement && e.parentElement!==document.body &&
          e.parentElement.getAttribute('data-type')!=='vscroller' &&
          e.parentElement.offsetHeight<=max) e=e.parentElement;
    // The mark keeps the line's place, so it needs a line tall enough.
    if(marked && look && e.offsetHeight>=24) e.setAttribute('data-slim-mark',look.text);
    else off(e);
  }
  var react=/^(أعجبني|إعجاب|تعليق|التعليق|مشاركة|like|comment|share)($|[ ,،.])/i;
  var count=/^[0-9٠-٩.,٫]+\s*(ألف|مليون|K|M)?\s*(تعليق|تعليقا|تعليقات|مشاركة|مشاركات|comments?|shares?)$/i;
  var close=/^(إغلاق|إخفاء|المزيد$|خيارات|بحث|البحث|إنشاء|رجوع|close|hide|more$|more options|search|create|back)/i;
  // The tall grey strip left between posts, holding nothing but an "x" or
  // nothing at all: shrunk to a thin divider.
  function strips(){
    // Not every version of the page has a "vscroller", so all boxes are seen.
    document.querySelectorAll('div').forEach(function(e){
      var h=e.offsetHeight;
      if(h<30 || h>100 || e.offsetWidth<innerWidth*0.9) return;
      if(!/^[×✕✖.…⋯]*$/.test(clean(e.textContent))) return;
      if(e.querySelector('video,input,[role="progressbar"]')) return;
      // A line of icons alone has no words either, but it carries the mark.
      if(e.closest('[data-slim-mark]') || e.querySelector('[data-slim-mark]')) return;
      if(Array.from(e.querySelectorAll('img')).some(function(i){return i.offsetWidth>40;})) return;
      ['height','min-height','max-height'].forEach(function(k){e.style.setProperty(k,'8px','important');});
      e.style.setProperty('padding','0','important');
      e.style.setProperty('overflow','hidden','important');
      Array.from(e.children).forEach(off);
      if(e.hasAttribute('data-actual-height')) e.setAttribute('data-actual-height','8');
    });
  }
  // The "x" at a post's corner may be a bare icon, with no button or label for
  // the search below to find it by: a small wordless thing at the far edge.
  function crosses(){
    var rtl=getComputedStyle(document.body).direction==='rtl' ||
      /[\u0600-\u06FF]/.test((document.body.textContent||'').slice(0,2000));
    document.querySelectorAll('div,span,i,img,[data-action-id]').forEach(function(e){
      var raw=(e.textContent||'').trim();
      // A glyph from an icon font, a cross, or a tappable box with no words.
      var icon=!e.children.length && /^([×✕✖]|[\uE000-\uF8FF]|[\uDB80-\uDBFF][\uDC00-\uDFFF])+$/.test(raw);
      if(!icon && !(e.hasAttribute('data-action-id') && !clean(raw).replace(/[×✕✖]/g,''))) return;
      var r=e.getBoundingClientRect();
      if(!r.width || r.width>60 || r.height>60) return;
      if(rtl ? r.left>50 : r.right<innerWidth-50) return;
      if(e.matches('video,input') || e.querySelector('video,input')) return;
      if(e.closest('[data-slim-mark]')) return;
      // Hidden from sight only: the line keeps its shape.
      e.style.setProperty('visibility','hidden','important');
    });
  }
  function run(){
    // An open photo keeps its own close button, or "back" loses the place.
    if(window.slimViewing) return;
    document.querySelectorAll('[role="button"],button,[aria-label]').forEach(function(e){
      if(!e.offsetParent) return;
      var a=clean(e.getAttribute('aria-label'));
      if(react.test(a) && e.offsetHeight<=70) return row(e,70,true);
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
    crosses();
    strips();
  }
  window.slimWatch(run,300);
  run();
})();
''';

/// Temporary, to find out how the leftover "x" buttons and grey strips are
/// built: describes the wordless things on screen. No post text is taken.
const kDomReportScript = r'''
(function(){
  var seen=[], out=['v1 '+innerWidth+'x'+innerHeight+' clean='+!!window.slimCleanPosts+
    ' vs='+document.querySelectorAll('[data-type="vscroller"]').length];
  function one(e){
    var r=e.getBoundingClientRect(), s=getComputedStyle(e), a=e.tagName.toLowerCase();
    Array.from(e.attributes).forEach(function(t){
      if(/^(class|role|type|data-)/.test(t.name)) a+=' '+t.name+'='+t.value.slice(0,24);
      else if(t.name==='aria-label') a+=' label='+t.value.slice(0,16);
    });
    var raw=(e.textContent||'').trim();
    if(raw.length<5) a+=' t='+Array.from(raw).map(function(c){return c.codePointAt(0).toString(16);}).join('.');
    return a+' ['+Math.round(r.width)+'x'+Math.round(r.height)+'@'+Math.round(r.left)+','+Math.round(r.top)+']'+
      ' n='+e.childElementCount+' bg='+s.backgroundColor.replace(/[rgba() ]/g,'')+
      (s.backgroundImage!=='none'?' bgimg':'')+(s.position!=='static'?' '+s.position:'');
  }
  [20,innerWidth/2,innerWidth-70].forEach(function(x){
    for(var y=8;y<innerHeight;y+=14){
      var e=document.elementFromPoint(x,y);
      if(!e || seen.indexOf(e)>=0 || /[A-Za-z\u0621-\u064A]/.test(e.textContent||'') || /^(IMG|VIDEO)$/.test(e.tagName) && e.offsetWidth>80) continue;
      seen.push(e);
      var chain=[one(e)];
      for(var p=e.parentElement,i=0;p && p!==document.body && i<3;p=p.parentElement,i++) chain.push(one(p));
      out.push(chain.join(' < '));
    }
  });
  return out.join('\n').slice(0,7000);
})()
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

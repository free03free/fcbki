import 'package:slimsocial_for_facebook/widgets/exit_button.dart';
import 'package:slimsocial_for_facebook/screens/groups_feed.dart';
import 'package:slimsocial_for_facebook/screens/places_control_page.dart';
import 'package:slimsocial_for_facebook/screens/backgrounds_page.dart';
import 'package:slimsocial_for_facebook/screens/main_screen.dart';
import 'package:slimsocial_for_facebook/screens/public_links_page.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/utils/stories_block.dart';
import 'package:slimsocial_for_facebook/screens/blocked_words_page.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/control_center_page.dart';
import 'package:slimsocial_for_facebook/screens/hide_list_page.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/screens/settings_lock_page.dart';
import 'package:slimsocial_for_facebook/utils/ad_filter.dart';
import 'package:slimsocial_for_facebook/utils/empty_rows.dart';
import 'package:slimsocial_for_facebook/utils/js.dart';
import 'package:slimsocial_for_facebook/utils/suggestions_filter.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:slimsocial_for_facebook/utils/video_block.dart';
import 'package:slimsocial_for_facebook/utils/video_inline.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';
import 'package:slimsocial_for_facebook/widgets/bar_button.dart';
import 'package:slimsocial_for_facebook/widgets/video_seek_bar.dart';
import 'package:slimsocial_for_facebook/widgets/settings_gesture.dart';

/// Pauses any video the moment it starts, while a photo is open.
const _kPauseOnPlay = r'''
window.slimNoPlay||(window.slimNoPlay=function(e){e.target.hasAttribute('data-ok')||(e.target.pause&&e.target.pause());},
document.addEventListener('play',window.slimNoPlay,true),
document.querySelectorAll('video').forEach(function(v){v.pause();}));''';

/// Lets videos play again once the photo is closed.
const _kAllowPlay = r'''
window.slimViewing=false;
window.slimNoPlay&&(document.removeEventListener('play',window.slimNoPlay,true),
window.slimNoPlay=null);''';

const _kKidScript = r'''
window.slimKid=window.slimKid||(function(){
  var raf, box, timer, viewing=false, pending=0, frame=0;
  function closers(){
    return Array.from(document.querySelectorAll('[aria-label]')).filter(function(e){
      return e.getClientRects().length && /^(رجوع|عودة|السابق|إغلاق|back|close)$/i.test(e.getAttribute('aria-label').trim());
    });
  }
  function state(){try{return JSON.stringify(history.state);}catch(e){return '';}}
  function scroller(){
    if(box && box.isConnected && box.contains(document.elementFromPoint(innerWidth/2,innerHeight/2))) return box;
    var n=document.elementFromPoint(innerWidth/2,innerHeight/2);
    while(n && n!==document.body && n!==document.documentElement){
      if(n.scrollHeight>n.clientHeight+5 && /auto|scroll/.test(getComputedStyle(n).overflowY)) return box=n;
      n=n.parentElement;
    }
    return document.scrollingElement;
  }
  function stop(){cancelAnimationFrame(raf);clearInterval(timer);}
  // In an open photo any sizeable video locks the swipe; in the feed only one
  // that fills the screen does.
  function locked(){
    var ok=/^\/(home\.php)?$/.test(location.pathname) ||
      (window.slimKid.free && !viewing) ||
      (viewing && !/^\/(reels?|watch|stories)(\/|$)|\/videos\//.test(location.pathname));
    if(!ok) return true;
    var min=innerHeight*(viewing?0.3:0.85);
    return Array.from(document.querySelectorAll('video,[data-video-url]')).some(function(v){
      var r=v.getBoundingClientRect();
      return Math.min(r.bottom,innerHeight)-Math.max(r.top,0)>=min;
    });
  }
  return {
    // What the "+N" tile may open: a photo, or the post holding all of them.
    view:/^\/(photo(\.php)?(\/|$)|media\/|[^\/]+\/photos\/[^\/]+\/\d+|(story|permalink)\.php$|groups\/[^\/]+\/(posts|permalink)\/[^\/]+|[^\/]+\/posts\/[^\/]+)/,
    stop:stop,
    // Finger moves arrive in bursts: they are added up and applied once per
    // drawn frame, so the page moves evenly.
    drag:function(d,w,o){
      viewing=!!o; pending+=d*innerWidth/w;
      if(!frame) frame=requestAnimationFrame(function(){
        var move=pending; pending=0; frame=0;
        if(!locked()) scroller().scrollTop+=move;
      });
    },
    fling:function(v,w,o){
      stop(); viewing=!!o;
      var s=v*innerWidth/w, last=performance.now();
      raf=requestAnimationFrame(function step(now){
        if(locked()) return;
        var dt=Math.max(0,now-last); last=now;
        scroller().scrollTop+=s*dt/1000;
        s*=Math.pow(0.998,dt);
        if(Math.abs(s)>30) raf=requestAnimationFrame(step);
      });
    },
    // Strict: only a photo grid opens (its "+N" tile, or any tile of two or
    // more photos side by side). A single picture ignores the tap.
    photo:function(x,y,w){
      var k=innerWidth/w, px=x*k, py=y*k, hit=document.elementFromPoint(px,py);
      if(!hit) return false;
      function inside(r){return px>=r.left && px<=r.right && py>=r.top && py<=r.bottom;}
      // The part of a picture that shows: a tile may crop a larger image.
      function shown(e){
        var r=e.getBoundingClientRect(), o={left:r.left,right:r.right,top:r.top,bottom:r.bottom};
        for(var n=e.parentElement;n && n!==document.body;n=n.parentElement){
          if(getComputedStyle(n).overflow==='visible') continue;
          var c=n.getBoundingClientRect();
          o.left=Math.max(o.left,c.left);o.right=Math.min(o.right,c.right);
          o.top=Math.max(o.top,c.top);o.bottom=Math.min(o.bottom,c.bottom);
        }
        return o;
      }
      function open(tile){
        var a=hit.closest('a[href]');
        if(a && !window.slimKid.view.test(a.pathname)) return false;
        var sc=scroller(), post=tile.closest('[data-tracking-duration-id]');
        window.slimKid.spot={el:sc,top:sc.scrollTop,href:location.href,path:location.pathname,state:state(),old:closers(),
          id:post&&post.getAttribute('data-tracking-duration-id'),y:post?post.getBoundingClientRect().top:0};
        window.slimViewing=true;
        hit.click();return true;
      }
      var count=/^(\+[0-9٠-٩۰-۹]+|[0-9٠-٩۰-۹]+\+)$/;
      var labels=Array.from(document.querySelectorAll('span,div')).filter(function(e){
        return !e.children.length && count.test(e.textContent.replace(/[\s\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]/g,''));
      });
      for(var i=0;i<labels.length;i++){
        var tile=labels[i];
        for(var j=0;j<6 && tile && !tile.querySelector('img');j++) tile=tile.parentElement;
        if(!tile || !tile.querySelector('img') || tile.offsetWidth>innerWidth*0.7) continue;
        if(inside(tile.getBoundingClientRect()) && tile.contains(hit)) return open(tile);
      }
      // Large pictures only: avatars and icons never make a grid.
      var pics=Array.from(document.querySelectorAll('img')).map(function(e){return {el:e,r:shown(e)};})
        .filter(function(p){return p.r.right-p.r.left>=innerWidth*0.25 && p.r.bottom-p.r.top>=80;});
      var t=pics.filter(function(p){return inside(p.r);}).pop();
      if(!t) return false;
      var post=t.el.closest('[data-tracking-duration-id]');
      var grid=pics.some(function(p){
        if(p===t || p.el.closest('[data-tracking-duration-id]')!==post) return false;
        var dx=Math.max(p.r.left-t.r.right,t.r.left-p.r.right);
        var dy=Math.max(p.r.top-t.r.bottom,t.r.top-p.r.bottom);
        // Neighbours: a thin gap on one axis, overlapping on the other.
        return (dx>=-2 && dx<=12 && dy<0) || (dy>=-2 && dy<=12 && dx<0);
      });
      return grid ? open(t.el) : false;
    },
    // True once the posts themselves are on screen again. The address alone
    // is not enough: a grid may open over the feed without changing it.
    there:function(){
      var p=window.slimKid.spot;
      if(!p) return true;
      if(location.pathname!==p.path) return false;
      var post=p.id && document.querySelector('[data-tracking-duration-id="'+CSS.escape(p.id)+'"]');
      var area=p.el!==document.scrollingElement && p.el.isConnected ? p.el : post && post.parentElement;
      if(area && area.getClientRects().length) return area.contains(document.elementFromPoint(innerWidth/2,innerHeight/2));
      return !closers().some(function(e){return p.old.indexOf(e)<0;});
    },
    back:function(){
      stop();
      var p=window.slimKid.spot;
      // Only a button that appeared with the photo: the page's own "back"
      // button (a group header, say) would leave the feed.
      var b=closers().filter(function(e){return !p || p.old.indexOf(e)<0;}).pop();
      // The page may reuse a button it already had: take one only if it is
      // on top right now, so it belongs to what covers the posts.
      if(!b && p && !window.slimKid.there()) b=closers().filter(function(e){
        var r=e.getBoundingClientRect();
        return e.contains(document.elementFromPoint(r.left+r.width/2,r.top+r.height/2));
      }).pop();
      if(p && window.slimKid.there()){}
      else if(b) b.click();
      else if(!p || location.href!==p.href || state()!==p.state) history.back();
      if(!p) return;
      var tries=0, good=0;
      timer=setInterval(function(){
        if(++tries>24) return clearInterval(timer);
        if(!window.slimKid.there()) return;
        var sc=p.el.isConnected?p.el:scroller();
        var post=p.id && document.querySelector('[data-tracking-duration-id="'+CSS.escape(p.id)+'"]');
        var off=post?post.getBoundingClientRect().top-p.y:p.top-sc.scrollTop;
        if(Math.abs(off)>8){sc.scrollTop+=off;good=0;}
        else if(++good>7) clearInterval(timer);
      },250);
    },
    banner:function(){
      function run(){
        document.querySelectorAll('span,div,a,button').forEach(function(e){
          if(e.children.length || !/^(فتح التطبيق|open app)$/i.test(e.textContent.replace(/[\u200E\u200F\u202A-\u202E\u2066-\u2069\uE000-\uF8FF\uD800-\uDFFF]/g,'').trim())) return;
          var n=e;
          while(n.parentElement && n.parentElement!==document.body && n.parentElement.offsetHeight<120) n=n.parentElement;
          n.style.setProperty('display','none','important');
        });
      }
      window.slimWatch(run,300);
      run();
    },
    more:function(x,y,w){
      var k=innerWidth/w, n=document.elementFromPoint(x*k,y*k);
      var re=/(عرض المزيد|see more)\s*$/i;
      for(var i=0;n && i<4;i++,n=n.parentElement){
        if(n.offsetHeight>300 || !re.test(n.textContent.trim())) continue;
        var all=[n].concat(Array.from(n.querySelectorAll('*')));
        for(var j=all.length-1;j>=0;j--){
          var e=all[j];
          if(re.test(e.textContent.trim()) && !e.closest('a[href]')){e.click();return;}
        }
        return;
      }
    }
  };
})()''';

/// The live feed, scroll only: a layer above the WebView swallows every touch,
/// so nothing on the page can be tapped.
/// [url] as an address kid mode may open, or null if it is not Facebook's.
Uri? kidSafeUri(Uri url) {
  final facebook =
      url.host == 'facebook.com' || url.host.endsWith('.facebook.com');
  if (!facebook || (url.scheme != 'https' && url.scheme != 'http')) return null;
  return url.replace(scheme: 'https');
}

class KidPage extends StatefulWidget {
  const KidPage({this.url, this.fromPosts = false, super.key});

  /// Opened from the posts screen, which stays underneath: "back" returns to it.
  final bool fromPosts;

  /// A public link to show instead of the feed. Null for the normal kid feed.
  final String? url;


  @override
  State<KidPage> createState() => _KidPageState();
}

class _KidPageState extends State<KidPage> with WidgetsBindingObserver {
  late final WebViewController _web;

  late final String _start = widget.url ?? PrefController.getHomePage();

  /// Where the public link ended up after Facebook's own redirects.
  Uri? _landed;

  bool get _isLink => widget.url != null;

  /// Facebook may rename a page's address shortly after it loads.
  DateTime _settleUntil = DateTime(0);

  /// While a saved link is still loading, its new address is its own.
  bool _settle(Uri uri) {
    if (!_isLink ||
        _viewing ||
        DateTime.now().isAfter(_settleUntil) ||
        !_isSite(uri.host) ||
        !_isViewPage(uri) ||
        _isAuth(uri.path)) return false;
    _landed = uri;
    return true;
  }

  bool get _inFront {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  DateTime _noticed = DateTime(0);

  /// At most one notice every 15 seconds, and none outside the app.
  void _notice(String text) {
    final now = DateTime.now();
    if (!_inFront || now.difference(_noticed).inSeconds < 15) return;
    _noticed = now;
    showToast(text);
  }

  /// Only Facebook's own sign-in pages, not any address holding these words.
  static bool _isAuth(String path) =>
      RegExp(r'^/(login|checkpoint)(\.php)?(/|$)').hasMatch(path);

  static bool _isFacebook(String host) =>
      host == 'facebook.com' || host.endsWith('.facebook.com');

  /// Facebook, or for a saved link to another site, only that site.
  bool _isSite(String host) {
    if (!_isLink) return _isFacebook(host);
    final first = Uri.parse(_start).host;
    // The first load may redirect, as short links do.
    if (_landed == null) return true;
    if (_isFacebook(first)) return _isFacebook(host);
    return host == first || host == _landed!.host;
  }

  /// The one page the child may stay on: the feed, or the chosen link.
  bool _isHome(Uri uri) {
    if (!_isLink) return uri.path.isEmpty || kFeedPaths.contains(uri.path);
    if (widget.url == kGroupsFeedUrl &&
        _isFacebook(uri.host.isEmpty ? 'facebook.com' : uri.host) &&
        isGroupsFeedPath(uri.path)) return true;
    String trim(String p) => p.replaceAll(RegExp(r'/+$'), '');
    return [Uri.parse(_start), _landed].any(
      (h) =>
          h != null &&
          trim(uri.path) == trim(h.path) &&
          uri.queryParameters['id'] == h.queryParameters['id'],
    );
  }

  /// True while a tapped photo is open; only then may photo pages load.
  bool _viewing = false;

  /// True from the child's tap on a video until it is closed with back.
  bool _playing = false;

  /// The playing video fills the screen. The touch layer stays above it.
  bool _full = false;

  /// Which way the full screen video is held.
  bool _landscape = false;

  Future<void> _turn(bool landscape) async {
    setState(() => _landscape = landscape);
    // The phone stays upright and only the video turns: resizing the page
    // makes Facebook redraw it, which loses the video and the place.
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await _run('window.slimVideo&&window.slimVideo.turn($landscape);');
  }

  Future<void> _enterFull({bool landscape = false}) async {
    var shape = '';
    try {
      shape = '${await (_photo ?? _web).runJavaScriptReturningResult(
        'window.slimVideo?window.slimVideo.full():"";',
      )}';
    } catch (e) {
      debugPrint('kid page: $e');
    }
    if (!mounted || !_playing) return;
    if (!shape.contains('wide') && !shape.contains('tall')) {
      showToast('تعذّر تكبير هذا الفيديو');
      return;
    }
    setState(() {
      _full = true;
      _paused = false;
    });
    // Only while in full screen: notices a pause, and the video's end.
    _pauseTimer?.cancel();
    _pauseTimer = Timer.periodic(
      const Duration(milliseconds: 700),
      (_) => _checkPaused(),
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (mounted && _full) await _turn(landscape);
  }

  bool _paused = false;
  Timer? _pauseTimer;

  /// The video timeline; off until turned on in settings.
  Widget _seekBar() {
    // Sideways, the bar turns with the video and clears the top bar.
    final side = _full && _landscape;
    return Positioned(
      left: 0,
      right: side ? null : 0,
      top: side ? 72 : null,
      bottom: side ? 0 : 16,
      child: SafeArea(
        child: RotatedBox(
          quarterTurns: side ? 1 : 0,
          child: VideoSeekBar(read: _videoPosition, run: _run),
        ),
      ),
    );
  }

  Future<String> _videoPosition() async {
    try {
      return '${await (_photo ?? _web).runJavaScriptReturningResult(
        'window.slimVideo&&window.slimVideo.pos?window.slimVideo.pos():"";',
      )}';
    } catch (e) {
      debugPrint('kid page: $e');
      return '';
    }
  }

  Future<void> _checkPaused() async {
    if (!mounted || !_full || _background) return;
    var paused = true;
    try {
      // With no video left the bar shows, so there is always a way out.
      paused = '${await (_photo ?? _web).runJavaScriptReturningResult(
            '(function(){var v=document.querySelector("video[data-ok]");'
            'return !v||v.paused;})()',
          )}' ==
          'true';
    } catch (e) {
      debugPrint('kid page: $e');
    }
    if (mounted && _full && paused != _paused) {
      setState(() => _paused = paused);
    }
  }

  Future<void> _exitFull() async {
    if (!_full) return;
    _pauseTimer?.cancel();
    if (mounted) setState(() => _full = false);
    _restoreScreen();
    await _run('window.slimVideo&&window.slimVideo.small();');
  }

  void _restoreScreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
  }

  /// The back button's choice for what the top bar is over now.
  BackCase get _barCase {
    if (_playing) return BackCase.video;
    if (_barLocked || _photo != null) return BackCase.photos;
    return BackCase.general;
  }

  /// True while a tap is still being checked for a photo.
  bool _probing = false;

  /// What the top bar follows: only a video or photo that really opened, so
  /// an ordinary tap does not redraw its buttons.
  bool get _barLocked => _playing || (_viewing && !_probing);

  /// No swipe reaches the page while this is true.
  bool get _locked => _viewing || _playing || _opening;

  /// A photo that needs a whole new page opens here, over the untouched feed.
  WebViewController? _photo;

  /// The page stays covered until the blocking scripts have been applied, so
  /// hidden things never show for a moment.
  bool _shielded = true;
  Timer? _shieldTimer;

  /// The posts as the "my groups" screen: nothing leads away from them.
  bool get _strict => widget.url == kGroupsFeedUrl && groupsOpenAsPosts;

  Timer? _retry;
  var _retries = 0;

  /// Temporary: puts [kDomReportScript]'s answer on the clipboard.
  Future<void> _copyReport() async {
    var text = '${await _web.runJavaScriptReturningResult(kDomReportScript)}';
    //Android hands a string back quoted
    if (text.startsWith('"')) text = jsonDecode(text) as String;
    await Clipboard.setData(ClipboardData(text: text));
    showToast('نُسخ التقرير، ألصقه في المحادثة');
  }

  /// Watches the posts screen for a "loading" that never ends.
  Timer? _stallWatch;
  var _stallReloads = 0;

  Future<void> _checkStall() async {
    if (!_postsReady || _background || _covered || _viewing || _playing) return;
    try {
      final looks = double.tryParse(
            '${await _web.runJavaScriptReturningResult(kStallScript)}',
          ) ??
          0;
      if (looks == 0) _stallReloads = 0;
      //35 seconds of it; twice at most, so a lasting fault does not loop
      if (looks < 7 || _stallReloads >= 2) return;
      //offline, the posts already shown are better than an empty page
      await InternetAddress.lookup('www.facebook.com')
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('kid page: $e');
      return;
    }
    if (!mounted || _background || _covered) return;
    _stallReloads++;
    showToast('توقف تحميل المنشورات، تتم إعادة التحميل');
    await _restartPosts();
  }

  /// Goes back to the start of the posts, covered until they are really there.
  Future<void> _restartPosts() async {
    _retry?.cancel();
    _retry = null;
    await _exitFull();
    if (!mounted) return;
    setState(() {
      _photo = null;
      _viewing = false;
      _playing = false;
      _opened = false;
    });
    _postsReady = false;
    _shield();
    await _web.loadRequest(Uri.parse(_start));
  }

  /// After a failed load: again, waiting longer each time, a minute at most.
  void _retryPosts() {
    if (!_strict || !mounted || (_retry?.isActive ?? false)) return;
    final wait = _retries < 5 ? 3 << _retries : 60;
    _retries++;
    _retry = Timer(Duration(seconds: wait > 60 ? 60 : wait), () {
      //off screen nothing is loaded; coming back tries at once
      if (mounted && !_background && !_covered) unawaited(_restartPosts());
    });
  }

  /// The page took too long: it stays covered until a refresh succeeds.
  bool _slow = false;

  void _shield() {
    _shieldTimer?.cancel();
    _shieldTimer = Timer(const Duration(seconds: 20), () {
      if (mounted) setState(() => _slow = true);
      _retryPosts();
    });
    setState(() {
      _shielded = true;
      _slow = false;
    });
  }

  bool _postsReady = false;

  Future<bool> _isGroupsScreen() async {
    for (var i = 0; i < 20 && mounted; i++) {
      try {
        final found =
            await _web.runJavaScriptReturningResult(kIsGroupsScreenScript);
        if ('$found' == 'true') {
          // Gives the pressed tab time to draw its posts.
          await Future<void>.delayed(const Duration(seconds: 1));
          final list =
              await _web.runJavaScriptReturningResult(kIsGroupsListScript);
          if ('$list' != 'true') return true;
          // Still on the list of groups: never shown, the tab is pressed again.
          await _run(kPressPostsTabScript, _web);
        }
      } catch (_) {
        // The page is still changing: ask again.
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  /// Reloads the posts screen if the page slipped to the home feed.
  Future<void> _guardPosts() async {
    if (widget.url != kGroupsFeedUrl) return;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted || !_postsReady || _locked) return;
    try {
      final home = await _web.runJavaScriptReturningResult(kIsHomeFeedScript);
      if ('$home' != 'true' || !mounted) return;
    } catch (_) {
      return;
    }
    _notice('مُنع الخروج من شاشة المنشورات');
    _postsReady = false;
    _shield();
    await _web.loadRequest(Uri.parse(_start));
  }

  /// Called only after the blocking scripts have been applied.
  void _reveal(Duration after) {
    _shieldTimer?.cancel();
    _shieldTimer = Timer(after, () {
      if (mounted) setState(() => _shielded = false);
    });
  }

  /// The photo layer has its own cover, for the same reason.
  bool _photoShielded = true;

  /// A second back press while closing would leave the feed.
  bool _closing = false;

  /// Back presses that did not bring the posts back.
  int _failedBacks = 0;

  @override
  void initState() {
    super.initState();
    // Covers the first load too, so a stalled one shows the notice.
    _shieldTimer = Timer(const Duration(seconds: 20), () {
      if (mounted) setState(() => _slow = true);
      _retryPosts();
    });
    WidgetsBinding.instance.addObserver(this);
    if (widget.url == kGroupsFeedUrl) {
      _stallWatch =
          Timer.periodic(const Duration(seconds: 5), (_) => _checkStall());
    }
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        kHomeSeenChannel,
        onMessageReceived: (_) {
          if (widget.url != kGroupsFeedUrl || !_postsReady || !mounted) return;
          _notice('مُنع الخروج من شاشة المنشورات');
          unawaited(_restartPosts());
        },
      )
      ..setUserAgent(PrefController.getUserAgent())
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final uri = Uri.parse(r.url);
            if (_viewing && r.isMainFrame && _isViewPage(uri)) {
              _openOver(uri);
              return NavigationDecision.prevent;
            }
            final facebook = uri.scheme == 'https' && _isSite(uri.host);
            final allowed = facebook &&
                (!r.isMainFrame ||
                    _isHome(uri) ||
                    _settle(uri) ||
                    // Lets the link's first load follow its redirects.
                    (_isLink && _landed == null) ||
                    _isAuth(uri.path));
            if (allowed) {
              if (_viewing && _isHome(uri) && mounted) {
                setState(() => _viewing = false);
                unawaited(_run(_kAllowPlay, _web));
              }
              return NavigationDecision.navigate;
            }
            if (r.isMainFrame) _notice('مُنعت صفحة: ${uri.path}');
            if (_viewing && mounted) {
              setState(() => _viewing = false);
              unawaited(_run(_kAllowPlay, _web));
              unawaited(_enforce());
            }
            return NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            _postsReady = false;
            unawaited(_exitFull());
            _settleUntil = DateTime.now().add(const Duration(seconds: 20));
            if (mounted) _shield();
            _blockVideos(_web);
          },
          onWebResourceError: (error) {
            if (!_strict || !(error.isForMainFrame ?? false)) return;
            //the browser's own error page stays hidden
            _postsReady = false;
            if (mounted) _shield();
            _retryPosts();
          },
          // Anything that leaves the feed is sent straight back.
          onUrlChange: (change) {
            if (_isLink && _landed == null) return;
            final uri = Uri.tryParse(change.url ?? '') ?? Uri();
            final path = uri.path;
            // In the viewer Facebook may show an album under a bare "/".
            if (_viewing && (path == '/' || _isViewPage(uri))) return;
            if (_ownPlayer(path)) return;
            // The posts tab moves to "/" without loading a new page.
            if (widget.url == kGroupsFeedUrl && path == '/') {
              unawaited(_guardPosts());
              return;
            }
            if (path.isEmpty ||
                _isHome(uri) ||
                _isAuth(path) ||
                _settle(uri)) return;
            _notice('أُغلقت صفحة: $path');
            if (_strict) {
              unawaited(_restartPosts());
              return;
            }
            _web.loadRequest(Uri.parse(_start));
          },
          onPageFinished: (url) async {
            _settleUntil = DateTime.now().add(const Duration(seconds: 8));
            if (_isLink) {
              _landed ??= Uri.tryParse(url);
              unawaited(LinkIcons.capture(_web, widget.url!));
            }
            await _blockVideos(_web);
            if (!_noVideo) {
              await _run('$kInlineVideoScript;window.slimVideo.strict();', _web);
            }
            final mark = widget.url == kGroupsFeedUrl ? postsMarkScript() : null;
            if (mark != null) await _run(mark, _web);
            await _applyFilters(_web);
            // Checked once per load: coming back from a photo must not
            // press the tab or check the screen again.
            if (widget.url == kGroupsFeedUrl && !_postsReady) {
              await _run(kOpenPostsTabScript, _web);
              // Stays covered unless this really is the groups screen.
              if (!await _isGroupsScreen()) {
                _notice('تعذر فتح منشورات المجموعات');
                _retryPosts();
                return;
              }
              await _run(kCleanPostsScript, _web);
              //ready first, so the guard's message is not dropped
              _postsReady = true;
              await _run(kHomeGuardScript, _web);
              _retries = 0;
              _retry?.cancel();
            }
            _reveal(const Duration(milliseconds: 1200));
            await _enforce();
          },
        ),
      );
    // A blocked address is never loaded.
    if (!_blocked) _web.loadRequest(Uri.parse(_start));
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(_noVideo);
    }
  }

  /// In kid mode videos stay off unless the parent turns them on. The posts
  /// opened by their button outside kid mode are the reader's own, so they play
  /// there; as the "my groups" screen they follow kid mode's rule. "Hide
  /// videos" still wins everywhere.
  bool get _noVideo {
    if (videosBlocked()) return true;
    if (widget.url == kGroupsFeedUrl &&
        !groupsOpenAsPosts &&
        !(sp.getBool('kid_mode') ?? false)) {
      return false;
    }
    return !(sp.getBool('kid_video') ?? false);
  }

  Future<void> _blockVideos(WebViewController view) async {
    if (_noVideo) await _run(kBlockVideosScript, view);
  }

  /// Everything that hides content, for the feed and the photo layer alike.
  Future<void> _applyFilters(WebViewController view) async {
    for (final js in [
      if (view != _web) _kPauseOnPlay,
      kHideSuggestionsScript,
      adFilterScript(
        placeholderText: 'ad_removed'.tr(),
        extraLabels: ['sponsored_keyword_fb'.tr()],
      ),
      CustomJs.removeAdsObserver,
      blockedWordsScript(PrefController.getHomePage()),
      storiesBlockScript(PrefController.getHomePage()),
      hideListScript(),
      controlScript(),
      backgroundScript(),
      placesScript(),
      kCollapseEmptyScript,
      '$kWatchScript$_kKidScript;window.slimKid.banner();',
    ]) {
      await _run(js, view);
    }
  }

  /// The app is not on screen.
  bool _background = false;

  /// Another screen lies over this one.
  bool _covered = false;

  /// What each page was last told, so it is told only of a change.
  final _asleep = <WebViewController, bool>{};

  /// A page nobody can see re-checks nothing and plays nothing.
  void _syncSleep() {
    void tell(WebViewController view, bool asleep) {
      if ((_asleep[view] ?? false) == asleep) return;
      _asleep[view] = asleep;
      unawaited(_run(sleepScript(asleep: asleep), view));
    }

    // The feed also sleeps while a photo page lies over it.
    final photo = _photo;
    tell(_web, _background || _covered || photo != null);
    if (photo != null) tell(photo, _background || _covered);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _covered = !(ModalRoute.of(context)?.isCurrent ?? true);
    // Nothing is loaded yet on the very first call.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_blocked) _syncSleep();
    });
  }

  /// Sleeps when the app leaves the screen; checks once when it returns, for
  /// changes made while it was away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" is only the notification shade or a system dialog.
    if (state == AppLifecycleState.inactive) return;
    _background = state != AppLifecycleState.resumed;
    if (!_blocked) _syncSleep();
    if (_background) return;
    if (_strict && !_postsReady) {
      unawaited(_restartPosts());
    } else {
      unawaited(_enforce());
    }
  }

  /// Runs on events only (address change, load end, resume), never on a timer.
  Future<void> _enforce() async {
    if (!_inFront || (_isLink && _landed == null)) return;
    final view = _photo ?? _web;
    final uri = Uri.tryParse(await view.currentUrl() ?? '');
    if (!mounted || uri == null || uri.host.isEmpty) return;
    final facebook = _isSite(uri.host);
    final path = uri.path;
    final allowed = facebook &&
        (path.isEmpty ||
            _isHome(uri) ||
            _isAuth(path) ||
            (_viewing && (path == '/' || _isViewPage(uri))) ||
            _ownPlayer(path) ||
            (widget.url == kGroupsFeedUrl && path == '/'));
    if (path == '/') unawaited(_guardPosts());
    if (allowed || _settle(uri)) return;
    _notice('أُغلقت صفحة: $path');
    await _exitFull();
    setState(() {
      _photo = null;
      _viewing = false;
      _playing = false;
      _opened = false;
    });
    await _web.loadRequest(Uri.parse(_start));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retry?.cancel();
    _stallWatch?.cancel();
    _shieldTimer?.cancel();
    _pauseTimer?.cancel();
    if (_full) _restoreScreen();
    super.dispose();
  }

  /// What may stay open after a tap on a photo grid. Facebook uses many
  /// addresses for an album, so any page but the feed and video sections is
  /// accepted: taps are ignored while [_viewing], so it is scroll only.
  bool _isViewPage(Uri uri) =>
      uri.path.isNotEmpty &&
      !kFeedPaths.contains(uri.path) &&
      !RegExp(r'^/(reels?|watch|stories)(/|$)|/videos/').hasMatch(uri.path);

  void _openOver(Uri uri) {
    late final WebViewController view;
    view = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(PrefController.getUserAgent())
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final next = Uri.parse(r.url);
            // A blocked word sends the photo home: close it instead.
            if (kFeedPaths.contains(next.path) && mounted) {
              setState(() {
                _photo = null;
                _viewing = false;
              });
              unawaited(_run(_kAllowPlay, _web));
              unawaited(_enforce());
              return NavigationDecision.prevent;
            }
            return next.scheme == 'https' &&
                    next.host.endsWith('.facebook.com') &&
                    _isViewPage(next)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onUrlChange: (_) => unawaited(_enforce()),
          onPageStarted: (_) {
            if (mounted) setState(() => _photoShielded = true);
            _blockVideos(view);
          },
          onPageFinished: (_) async {
            await _blockVideos(view);
            await _applyFilters(view);
            await Future<void>.delayed(const Duration(milliseconds: 600));
            if (mounted && _photo == view) {
              setState(() => _photoShielded = false);
              await _enforce();
            }
          },
        ),
      )
      ..loadRequest(uri);
    final platform = view.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(_noVideo);
    }
    setState(() {
      _photoShielded = true;
      _photo = view;
    });
  }

  Future<void> _run(String? js, [WebViewController? view]) async {
    if (js == null) return;
    try {
      await (view ?? _photo ?? _web).runJavaScript(js);
    } catch (e) {
      debugPrint('kid page: $e');
    }
  }

  void _scroll(String call) => _run(
        '$_kKidScript;window.slimKid.free=$_isLink;window.slimKid.$call;',
      );

  /// Plays the video under the finger where it is; its tap never reaches
  /// Facebook. True when there was a video there.
  Future<bool> _playAt(double x, double y, double width) async {
    try {
      final played = await (_photo ?? _web).runJavaScriptReturningResult(
        '$kInlineVideoScript;window.slimVideo.at('
        '$x*innerWidth/$width,$y*innerWidth/$width);',
      );
      if ('$played' == 'true') {
        _scroll('stop()');
        if (mounted) setState(() => _playing = true);
        return true;
      }
      //a player with nothing to play: say so rather than ignore the tap
      if ('$played'.contains('nosrc')) {
        _notice('تعذر تشغيل هذا الفيديو');
        return true;
      }
    } catch (e) {
      debugPrint('kid page: $e');
    }
    return false;
  }

  /// A video being fetched by Facebook; the page stays locked meanwhile.
  bool _opening = false;

  /// The playing video came with a screen of Facebook's own, to be left after.
  bool _opened = false;

  /// Facebook shows a tapped video on its /watch page. It stays closed, except
  /// for the one video being opened or played from an opened grid.
  bool _ownPlayer(String path) =>
      (_opening || _opened) && RegExp(r'^/watch(/|$)').hasMatch(path);

  /// Ends such a video and returns to the grid; anything left over is closed.
  Future<void> _closeVideo() async {
    await _exitFull();
    await _run('window.slimVideo&&window.slimVideo.stop();');
    await _run('window.slimVideo&&window.slimVideo.leave();');
    if (mounted) {
      setState(() {
        _playing = false;
        _opened = false;
      });
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) await _enforce();
  }

  Future<void> _openVideo(double x, double y, double width) async {
    final view = _photo ?? _web;
    Future<bool> ask(String call) async =>
        '${await view.runJavaScriptReturningResult(
          '$kInlineVideoScript;window.slimVideo.$call;',
        )}' ==
        'true';
    setState(() => _opening = true);
    try {
      if (!await ask(
        'open($x*innerWidth/$width,$y*innerWidth/$width)',
      )) return;
      for (var i = 0; i < 20 && mounted && _viewing; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (await ask('adopt()')) {
          // The player may swap its video while settling: take it again.
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          if (!mounted || !_viewing) return;
          await ask('adopt()');
          if (!mounted) return;
          setState(() {
            _playing = true;
            _opened = true;
          });
          // Full screen covers Facebook's player and its other videos.
          await _enterFull();
          return;
        }
      }
      // No video came: close what the tap opened.
      await _run('window.slimVideo.leave();', view);
      _notice('تعذر تشغيل هذا الفيديو');
    } catch (e) {
      debugPrint('kid page: $e');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _tap(double x, double y, double width) async {
    if (_opening) return;
    if (_playing) {
      await _run('window.slimVideo&&window.slimVideo.toggle();');
      await _checkPaused();
      return;
    }
    // Inside an opened grid only a video answers a tap; photos stay scroll only.
    if (_viewing) {
      if (!_noVideo && !_closing && !(_photo != null && _photoShielded)) {
        if (!await _playAt(x, y, width)) await _openVideo(x, y, width);
      }
      return;
    }
    if (_shielded) return;
    // Other sites are scroll only: their buttons are unknown.
    if (_isLink && !_isFacebook(Uri.parse(_start).host)) return;
    if (!_noVideo && await _playAt(x, y, width)) return;
    // Locks the page at once; the bar waits for the answer.
    setState(() {
      _viewing = true;
      _probing = true;
    });
    await _run(_kPauseOnPlay, _web);
    var opened = false;
    try {
      final result = await _web.runJavaScriptReturningResult(
        '$_kKidScript;window.slimKid.photo($x,$y,$width);',
      );
      opened = '$result' == 'true';
    } catch (e) {
      debugPrint('kid page: $e');
    }
    if (mounted) {
      setState(() {
        _probing = false;
        if (!opened) _viewing = false;
      });
    }
    if (!opened && mounted) {
      await _run(_kAllowPlay, _web);
      _scroll('more($x,$y,$width)');
    }
  }

  // Never reloads the feed: the reader returns to the same post.
  Future<void> _back() async {
    if (_opening) return;
    if (_opened) {
      await _closeVideo();
      return;
    }
    // Back leaves full screen first; the video keeps playing.
    // With the setting on, the same press also closes the video.
    if (_full) {
      await _exitFull();
      if (!(sp.getBool('video_back_once') ?? false)) return;
    }
    if (_playing) {
      await _run('window.slimVideo&&window.slimVideo.stop();');
      if (mounted) setState(() => _playing = false);
      return;
    }
    if (_photo != null) {
      setState(() {
        _photo = null;
        _viewing = false;
      });
      await _run(_kAllowPlay, _web);
      await _enforce();
      return;
    }
    if (_closing) return;
    _closing = true;
    await _run('$_kKidScript;window.slimKid.back();');
    // Stay in viewing mode until the feed is really back. Ending it on a fixed
    // delay made a slow phone look off-feed, and the feed was reloaded.
    var returned = false;
    for (var i = 0; i < 20 && !returned; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      try {
        final there = await _web.runJavaScriptReturningResult(
          '!window.slimKid||window.slimKid.there();',
        );
        returned = '$there' == 'true';
      } catch (e) {
        debugPrint('kid page: $e');
      }
    }
    _closing = false;
    if (!mounted) return;
    // Keep the back button while the grid is still up. A second failure
    // releases it, so the reader is never held in this mode.
    if (!returned && ++_failedBacks < 2) return;
    _failedBacks = 0;
    setState(() => _viewing = false);
    await _run(_kAllowPlay, _web);
    await _enforce();
  }

  /// Parent option: no home feed and no address outside the saved list.
  bool get _onlySaved => sp.getBool('kid_only_saved') ?? false;

  bool get _blocked =>
      _onlySaved &&
      !(widget.url == kGroupsFeedUrl && groupsOpenAsPosts) &&
      !_places.any(
        (l) => Uri.parse(l.url).replace(scheme: 'https') == Uri.parse(_start),
      );

  Future<void> _toggleOnlySaved() async {
    if (!await unlockSettingsIfNeeded(context)) return;
    final on = !_onlySaved;
    await sp.setBool('kid_only_saved', on);
    if (!mounted) return;
    showToast(on ? 'مجموعاتي وصفحاتي فقط' : 'أُلغي حصر المجموعات');
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'kid'),
        builder: (_) => const KidPage(),
      ),
    );
  }

  Widget _savedOnly() => WillPopScope(
        onWillPop: () async => _isLink,
        child: Scaffold(
        backgroundColor: background('bg_groups'),
        appBar: AppBar(
          title: const Text('مجموعاتي وصفحاتي'),
          actions: [
            IconButton(
              tooltip: 'إلغاء الحصر',
              icon: const Icon(Icons.shield),
              onPressed: _toggleOnlySaved,
            ),
            IconButton(icon: const Icon(Icons.lock), onPressed: _leave),
            const ExitButton(),
          ],
        ),
        body: ListView(
          children: [
            if (_places.isEmpty)
              const ListTile(title: Text('لا توجد مجموعات أو صفحات محفوظة')),
            for (final link in _places)
              ListTile(
                title: Text(link.displayName()),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'kid'),
                    builder: (_) => KidPage(
                      url: Uri.parse(link.url)
                          .replace(scheme: 'https')
                          .toString(),
                    ),
                  ),
                ),
              ),
          ],
        ),
        ),
      );

  bool get _groupsAndPages =>
      _onlySaved ||
      (sp.getBool('kid_groups') ?? false) ||
      (sp.getBool('kid_public_links') ?? false);

  /// The saved groups and pages the parent allowed in kid mode: the only
  /// places the child can move to from here.
  /// The posts screen offers the saved places too, whatever the switches say.
  bool get _listed =>
      _groupsAndPages || widget.url == kGroupsFeedUrl || widget.fromPosts;

  List<NamedFbLink> get _places => [
        // Groups and Facebook pages go together: either switch allows both.
        if (_listed) ...PrefController.getGroupLinks(),
        if (_listed) ...PrefController.getCustomPublicLinks(),
      ].where((link) {
        final uri = Uri.tryParse(link.url);
        return uri != null &&
            // Other sites still need their own switch.
            (_isFacebook(uri.host) ||
                (!_onlySaved && (sp.getBool('kid_public_links') ?? false))) &&
            (uri.scheme == 'https' || uri.scheme == 'http') &&
            uri.host.isNotEmpty;
      }).toList();

  /// Moves to another saved place. A new screen, so nothing of the previous
  /// page (its address, an open photo, a playing video) carries over.
  /// One row of the switch sheet; the place now open is marked.
  Widget _placeCard(BuildContext context, NamedFbLink link) {
    final colors = Theme.of(context).colorScheme;
    final uri = Uri.parse(link.url).replace(scheme: 'https');
    final current = uri == Uri.parse(_start);
    final group = uri.path.startsWith('/groups/');
    final icon = LinkIcons.shown ? LinkIcons.of(link.url) : null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      elevation: current ? 0 : 1.5,
      //white on the tinted sheet; in the dark, a step lighter than it
      color: current
          ? colors.primaryContainer
          : colors.brightness == Brightness.light
              ? Colors.white
              : colors.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        //the outline also separates cards on a background of the same colour
        side: current
            ? BorderSide(color: colors.primary, width: 1.5)
            : BorderSide(color: colors.outlineVariant),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: colors.primary,
          foregroundImage: icon == null ? null : MemoryImage(icon),
          child: Icon(
            group ? Icons.groups : Icons.flag,
            color: colors.onPrimary,
          ),
        ),
        title: Text(
          link.displayName(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: current ? colors.onPrimaryContainer : null,
          ),
        ),
        subtitle: Text(group ? 'مجموعة' : 'صفحة'),
        trailing:
            current ? Icon(Icons.check_circle, color: colors.primary) : null,
        onTap: () => Navigator.of(context).pop(uri.toString()),
      ),
    );
  }

  Future<void> _switchPlace() async {
    final url = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: background('bg_groups') ??
          (Theme.of(context).brightness == Brightness.light
              ? const Color(0xFFDFE4EE)
              : Theme.of(context).colorScheme.surface),
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        final places = _places;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(top: 10),
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'مجموعاتي وصفحاتي',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 10),
                    itemCount: places.length,
                    itemBuilder: (context, i) =>
                        _placeCard(context, places[i]),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (url == null || url == _start || !mounted) return;
    final fromPosts = widget.url == kGroupsFeedUrl;
    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'kid'),
      builder: (_) =>
          KidPage(url: url, fromPosts: fromPosts || widget.fromPosts),
    );
    //the posts stay underneath, at the same place, for the way back
    if (fromPosts) {
      await Navigator.of(context).push(route);
    } else {
      await Navigator.of(context).pushReplacement(route);
    }
  }

  /// Switched off in settings: the list of groups takes the screen again.
  void _afterSettings() {
    if (!mounted) return;
    if (groupsOpenAsPosts) {
      final platform = _web.platform;
      if (platform is AndroidWebViewController) {
        platform.setMediaPlaybackRequiresUserGesture(_noVideo);
      }
      //loaded again, so whatever was changed in settings applies at once
      unawaited(_restartPosts());
      return;
    }
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) =>
              const PublicLinksPage(groups: true, autoOpen: false),
        ),
        (_) => false,
      ),
    );
  }

  Future<void> _leave() async {
    if (!await unlockSettingsIfNeeded(context)) return;
    await sp.setBool('kid_mode', false);
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => mainScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Follows every change of the photo layer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_blocked) _syncSleep();
    });
    return _page(context);
  }

  Widget _page(BuildContext context) => _blocked
      ? _savedOnly()
      : WillPopScope(
        onWillPop: () async {
          if (_locked) {
            await _back();
            return false;
          }
          //"back" starts the posts over and shows nothing else
          if (_strict) {
            await _restartPosts();
            return false;
          }
          // Only the lock button (with its password) leaves the kid feed.
          // Leaving the posts screen always lands on "my groups", with
          // nothing behind it. Kid mode has no such screen: it asks the PIN.
          if (widget.url == kGroupsFeedUrl) {
            if (sp.getBool('kid_mode') ?? false) {
              return unlockSettingsIfNeeded(context);
            }
            unawaited(
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const PublicLinksPage(groups: true, autoOpen: false),
                ),
                (_) => false,
              ),
            );
            return false;
          }
          return _isLink;
        },
        child: Scaffold(
        backgroundColor: _full ? Colors.black : null,
        appBar: _full ? null : AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: _barCase.style > 1 ? 104 : null,
          leading: showBack(kBackReaderKey) &&
                  _isLink &&
                  Navigator.of(context).canPop()
              ? BarButton(
                  icon: const Icon(Icons.arrow_back),
                  isBack: true,
                  backCase: _barCase,
                  onPressed: () => Navigator.of(context).maybePop(),
                )
              : null,
          // Shrinks, rather than being cut off, when the buttons take room.
          titleSpacing: 4,
          //with no way back, the title is the way into settings
          title: _strict
              ? SettingsGesture(
                  onClosed: _afterSettings,
                  child: Text(isHidden('title') ? '' : 'Facebook'),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(isHidden('title') ? '' : 'Facebook'),
                ),
          actions: [
            if (_playing) ...[
              BarButton(
                tooltip: 'ملء الشاشة عموديًا',
                icon: const Icon(Icons.fullscreen),
                onPressed: () => _enterFull(),
              ),
              BarButton(
                tooltip: 'ملء الشاشة أفقيًا',
                icon: const Icon(Icons.screen_rotation),
                onPressed: () => _enterFull(landscape: true),
              ),
            ],
            // A saved link already has its own back arrow: not a second one.
            if (showBack(kBackReaderKey) &&
                _barLocked &&
                !(_isLink && Navigator.of(context).canPop()))
              BarButton(
                icon: const Icon(Icons.arrow_back),
                isBack: true,
                backCase: _barCase,
                onPressed: _back,
              ),
            if (!_barLocked && groupsFeedEnabled && widget.url != kGroupsFeedUrl)
              BarButton(
                tooltip: 'منشورات المجموعات',
                icon: const Icon(Icons.dynamic_feed),
                onPressed: () => widget.fromPosts
                    ? Navigator.of(context).pop()
                    : openGroupsFeed(context),
              ),
            if (!_playing &&
                _isLink &&
                (widget.url == kGroupsFeedUrl || widget.fromPosts
                    ? _places.isNotEmpty
                    : _places.length > 1))
              BarButton(
                tooltip: 'مجموعاتي وصفحاتي',
                icon: const Icon(Icons.swap_horiz),
                onPressed: _switchPlace,
              ),
            if ((sp.getBool('weak_net_shown') ?? false) && !_barLocked)
              BarButton(
                tooltip: 'وضع الإنترنت الضعيف',
                icon: Icon(
                  (sp.getBool('weak_net') ?? false)
                      ? Icons.signal_cellular_off
                      : Icons.network_check,
                ),
                onPressed: () async {
                  final on = !(sp.getBool('weak_net') ?? false);
                  await sp.setBool('weak_net', on);
                  if (!mounted) return;
                  setState(() {});
                  _notice(on ? 'وضع الإنترنت الضعيف يعمل' : 'تم إيقافه');
                  _shield();
                  await _web.loadRequest(Uri.parse(_start));
                },
              ),
            if (widget.url == kGroupsFeedUrl && !_playing)
              BarButton(
                tooltip: 'نسخ تقرير الصفحة',
                icon: const Icon(Icons.bug_report),
                onPressed: _copyReport,
              ),
            BarButton(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                setState(() {
                  _viewing = false;
                  _playing = false;
                  _photo = null;
                });
                _shield();
                _web.loadRequest(Uri.parse(_start));
              },
            ),
            if (!_isLink && !_playing)
              BarButton(
                tooltip: 'مجموعاتي وصفحاتي فقط',
                icon: const Icon(Icons.shield_outlined),
                onPressed: _toggleOnlySaved,
              ),
            if (!_isLink)
              BarButton(icon: const Icon(Icons.lock), onPressed: _leave),
            const ExitButton(),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _web),
            if (_photo != null)
              Positioned.fill(
                child: WebViewWidget(
                  key: ObjectKey(_photo),
                  controller: _photo!,
                ),
              ),
            if (_shielded || (_photo != null && _photoShielded))
              Positioned.fill(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surface,
                  child: Center(
                    child: _shielded && _slow
                        ? const Text('تعذّر التحميل، اضغط زر التحديث')
                        : const CircularProgressIndicator(),
                  ),
                ),
              ),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragDown: (_) => _scroll('stop()'),
                  // Strict: no swipe reaches the page while a video plays. Open
                  // photos scroll, unless the page's own check sees a video.
                  onVerticalDragUpdate: (d) {
                    if (_playing) return;
                    _scroll(
                      'drag(${-d.delta.dy},${box.maxWidth},$_viewing)',
                    );
                  },
                  onVerticalDragEnd: (d) {
                    if (_playing) return;
                    _scroll(
                      'fling(${-(d.primaryVelocity ?? 0)},${box.maxWidth},'
                      '$_viewing)',
                    );
                  },
                  // Only photos and "see more" are passed on to the page.
                  onTapUp: (d) => _tap(
                    d.localPosition.dx,
                    d.localPosition.dy,
                    box.maxWidth,
                  ),
                ),
              ),
            ),
            // In full screen these come and go with the top bar.
            if (_playing &&
                (!_full || _paused) &&
                (sp.getBool('video_seek') ?? false))
              _seekBar(),
            // The bar shows only while the video is paused or over. It lies over
            // the page, so showing it does not resize anything.
            if (_full && _paused)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ColoredBox(
                  color: Colors.black,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (!showBack(kBackReaderKey))
                          const SizedBox.shrink()
                        else
                        BarButton(
                          tooltip: 'رجوع',
                          color: Colors.white,
                          icon: const Icon(Icons.arrow_back),
                          isBack: true,
                          backCase: BackCase.full,
                          onPressed: _back,
                        ),
                        BarButton(
                          tooltip: 'تدوير',
                          color: Colors.white,
                          icon: const Icon(Icons.screen_rotation),
                          onPressed: () => _turn(!_landscape),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      );
}

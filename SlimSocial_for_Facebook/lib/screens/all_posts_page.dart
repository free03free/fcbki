import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';
import 'package:slimsocial_for_facebook/screens/hide_list_page.dart';
import 'package:slimsocial_for_facebook/screens/control_center_page.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/backgrounds_page.dart';
import 'package:slimsocial_for_facebook/screens/blocked_words_page.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';
import 'package:slimsocial_for_facebook/utils/video_block.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

const _countKey = 'feed_count';

/// Reads the posts now on the page. A post may span several blocks, so a
/// block with no time line belongs to the post above it.
const _kReadPosts = r'''
(function(){
  function clean(s){
    return s.replace(/[\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\uE000-\uF8FF]|[\uDB80-\uDBFF][\uDC00-\uDFFF]/g,'').trim();
  }
  function num(s){
    return parseInt(s.replace(/[٠-٩]/g,function(d){return d.charCodeAt(0)-1632;}),10);
  }
  var months=[/^(يناير|جانفي|january|jan)/i,/^(فبراير|فيفري|february|feb)/i,/^(مارس|march|mar)/i,
    /^(أبريل|ابريل|أفريل|افريل|april|apr)/i,/^(مايو|ماي|may)/i,/^(يونيو|جوان|june|jun)/i,
    /^(يوليو|جويلية|july|jul)/i,/^(أغسطس|اغسطس|أوت|اوت|august|aug)/i,/^(سبتمبر|september|sep)/i,
    /^(أكتوبر|اكتوبر|october|oct)/i,/^(نوفمبر|november|nov)/i,/^(ديسمبر|december|dec)/i];
  // Minutes since the time written on a line, or null if it is not a time.
  function age(line){
    var t=line.split(/[•·]/)[0].trim(), m;
    if(/^(الآن|الان|just now)$/i.test(t)) return 0;
    if(/^(أمس|امس|yesterday)/i.test(t)) return 1440;
    m=t.match(/^([0-9٠-٩]+)\s*(دقيقة|دقائق|د|ساعات|ساعة|س|أيام|يوم|ي|أسابيع|أسبوع|أ|min|m|h|d|w)$/i);
    if(m){
      var u=m[2].toLowerCase();
      var k=/^(د|دقيقة|دقائق|m|min)$/.test(u)?1:/^(س|ساعة|ساعات|h)$/.test(u)?60:/^(ي|يوم|أيام|d)$/.test(u)?1440:10080;
      return num(m[1])*k;
    }
    m=t.match(/^([0-9٠-٩]{1,2})\s+([^\s0-9،,]+)[،,]?\s*([0-9٠-٩]{4})?/);
    if(!m) return null;
    for(var i=0;i<12;i++){
      if(!months[i].test(m[2])) continue;
      var now=new Date(), y=m[3]?num(m[3]):now.getFullYear();
      var date=new Date(y,i,num(m[1]));
      if(!m[3] && date>now) date.setFullYear(y-1);
      return Math.max(0,Math.round((now-date)/60000));
    }
    return null;
  }
  var skip=/^(أعجبني|إعجاب|تعليق|مشاركة|متابعة|اكتب تعليق.*|عرض المزيد|see more|like|comment|share|follow|[.…•·⋯]+|\+[0-9٠-٩]+|[0-9٠-٩.,٫]+\s*(ألف|مليون|K|M)?(\s*(تعليق|تعليقًا|تعليقات|مشاركة|مشاركات|comments?|shares?))?)$/i;
  document.querySelectorAll('span,div').forEach(function(e){
    if(!e.children.length && /^(عرض المزيد|see more)$/i.test(clean(e.textContent)) && !e.closest('a[href]')) e.click();
  });
  var posts=[], current=null;
  document.querySelectorAll('div[data-tracking-duration-id],div[role="article"]').forEach(function(block){
    if(block.parentElement.closest('div[data-tracking-duration-id],div[role="article"]')) return;
    var lines=block.innerText.split('\n').map(clean).filter(Boolean);
    // Adverts are never listed.
    if(lines.slice(0,6).some(function(l){return /^(ممول|إعلان ممول|sponsored)(\s*[•·].*)?$/i.test(l);})){
      current=null; return;
    }
    var at=-1, minutes=null;
    for(var i=0;i<Math.min(lines.length,6) && at<0;i++){
      minutes=age(lines[i]);
      if(minutes!==null) at=i;
    }
    if(at>=0){
      current={author:lines.slice(0,at).filter(function(l){return !skip.test(l);})[0]||'',
        time:lines[at].split(/[•·]/)[0].trim(),minutes:minutes,text:[],images:[]};
      posts.push(current);
      lines=lines.slice(at+1);
    }
    if(!current) return;
    lines.forEach(function(l){ if(!skip.test(l) && current.text.indexOf(l)<0) current.text.push(l); });
    block.querySelectorAll('img').forEach(function(img){
      if(img.offsetWidth>=innerWidth*0.25 && img.offsetHeight>=80 && /^https:/.test(img.src) &&
         current.images.indexOf(img.src)<0) current.images.push(img.src);
    });
  });
  posts.forEach(function(p){p.text=p.text.join('\n');});
  return JSON.stringify(posts.filter(function(p){return p.text || p.images.length;}));
})();
''';

const _kScrollDown = r'''
(function(){
  var n=document.elementFromPoint(innerWidth/2,innerHeight/2);
  while(n && n!==document.body && !(n.scrollHeight>n.clientHeight+5 &&
      /auto|scroll/.test(getComputedStyle(n).overflowY))) n=n.parentElement;
  (n && n!==document.body ? n : document.scrollingElement).scrollTop+=innerHeight*0.9;
})();
''';

class _Post {
  _Post(this.source, Map<String, dynamic> j)
      : author = j['author'] as String,
        time = j['time'] as String,
        minutes = (j['minutes'] as num).toInt(),
        text = j['text'] as String,
        images = (j['images'] as List).cast<String>();

  _Post.from(_Post old, {required this.author, required this.text})
      : source = old.source,
        time = old.time,
        minutes = old.minutes,
        images = old.images;

  final NamedFbLink source;
  final String author;
  final String time;
  final int minutes;
  final String text;
  final List<String> images;

  /// Without the time, which changes between two loads ("5 د", "6 د").
  String get key {
    final body = text.isNotEmpty
        ? (text.length > 60 ? text.substring(0, 60) : text)
        : (images.isEmpty ? time : Uri.parse(images.first).path);
    return '${source.url}|$author|$body';
  }
}

/// The newest posts of every saved group and page, in one list, read only.
class AllPostsPage extends StatefulWidget {
  const AllPostsPage({super.key});

  @override
  State<AllPostsPage> createState() => _AllPostsPageState();
}

class _AllPostsPageState extends State<AllPostsPage> {
  late final WebViewController _web;
  Completer<void>? _loaded;

  final _posts = <_Post>[];
  final _empty = <String>[];
  String? _status;
  String? _problem;

  /// Raised by every new run, so an older one stops.
  int _run = 0;

  int get _count => sp.getInt(_countKey) ?? 3;

  /// How many times [_count] is read from each link; grows on scrolling down.
  int _page = 1;
  int get _limit => _count * _page;

  /// The last load brought nothing new.
  bool _end = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(PrefController.getUserAgent())
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final uri = Uri.tryParse(r.url);
            final facebook = uri != null &&
                uri.scheme == 'https' &&
                (uri.host == 'facebook.com' ||
                    uri.host.endsWith('.facebook.com'));
            return facebook
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            if (!(_loaded?.isCompleted ?? true)) _loaded!.complete();
          },
        ),
      );
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(true);
    }
    unawaited(_collect());
  }

  @override
  void dispose() {
    _run++;
    super.dispose();
  }

  List<NamedFbLink> get _sources => PrefController.getGroupLinks()
      .where((l) => Uri.tryParse(l.url)?.host.endsWith('facebook.com') ?? false)
      .toList();

  Future<void> _collect({bool more = false}) async {
    final run = ++_run;
    final sources = _sources;
    final before = _posts.length;
    setState(() {
      if (more) {
        _page++;
      } else {
        _page = 1;
        _posts.clear();
      }
      _end = false;
      _empty.clear();
      _problem = null;
      _status = '';
    });
    for (var i = 0; i < sources.length; i++) {
      if (!mounted || run != _run) return;
      final source = sources[i];
      setState(() {
        _status = '${i + 1}/${sources.length}: ${source.displayName()}';
      });
      List<_Post> found;
      try {
        found = await _read(source, run);
      } catch (e) {
        debugPrint('all posts: $e');
        found = [];
      }
      if (!mounted || run != _run) return;
      setState(() {
        if (found.isEmpty) _empty.add(source.displayName());
        final known = _posts.map((p) => p.key).toSet();
        _posts.addAll(
          found.where(
            (p) =>
                !known.contains(p.key) &&
                !hasBlockedWord('${p.author} ${p.text}'),
          ),
        );
        //while loading more, nothing moves under the reader's finger
        if (!more) _posts.sort((a, b) => a.minutes.compareTo(b.minutes));
      });
    }
    if (mounted && run == _run) {
      setState(() {
        _status = null;
        _end = more && _posts.length == before;
      });
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollUpdateNotification &&
        n.metrics.extentAfter < 600 &&
        _status == null &&
        !_end &&
        _posts.isNotEmpty) {
      unawaited(_collect(more: true));
    }
    return false;
  }

  Future<List<_Post>> _read(NamedFbLink source, int run) async {
    var uri = Uri.parse(source.url).replace(scheme: 'https');
    // A group lists by relevance unless asked for the newest.
    if (uri.path.startsWith('/groups/')) {
      uri = uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          'sorting_setting': 'CHRONOLOGICAL',
        },
      );
    }
    _loaded = Completer<void>();
    await _web.loadRequest(uri);
    await _loaded!.future
        .timeout(const Duration(seconds: 25), onTimeout: () {});
    await Future<void>.delayed(const Duration(seconds: 3));

    final path = Uri.tryParse(await _web.currentUrl() ?? '')?.path ?? '';
    if (path.startsWith('/login') || path.startsWith('/checkpoint')) {
      if (mounted) {
        setState(() => _problem = 'سجّل الدخول إلى فيسبوك أولاً');
      }
      return [];
    }

    final found = <String, _Post>{};
    for (var step = 0; step < 6 + _limit * 2; step++) {
      if (!mounted || run != _run) break;
      await _web.runJavaScript(kBlockVideosScript);
      var result = jsonDecode(
        (await _web.runJavaScriptReturningResult(_kReadPosts)).toString(),
      );
      // Android wraps a returned string in one more layer of quotes.
      if (result is String) result = jsonDecode(result);
      for (final item in result as List) {
        final post = _Post(source, item as Map<String, dynamic>);
        final old = found[post.key];
        if (old == null || post.images.length > old.images.length) {
          found[post.key] = post;
        }
      }
      // One extra, as the last one may still be loading its pictures.
      if (found.length > _limit) break;
      await _web.runJavaScript(_kScrollDown);
      await Future<void>.delayed(const Duration(milliseconds: 1300));
    }
    final posts = found.values.toList()
      ..sort((a, b) => a.minutes.compareTo(b.minutes));
    return posts
        .map(_afterHideList)
        .whereType<_Post>()
        .take(_limit)
        .toList();
  }

  /// The "hide pictures" switches of the settings and both control panels.
  bool get _noImages =>
      isHidden('images') ||
      (sp.getBool('gp_images') ?? false) ||
      CustomCss.hideImagesCss.isEnabled();

  /// [post] as the hide list leaves it, or null when it is hidden as a whole.
  _Post? _afterHideList(_Post post) {
    var author = post.author;
    final lines = post.text.split('\n');
    for (final item in hideList()) {
      final name = (item['t'] as String).trim().toLowerCase();
      bool same(String line) => line.trim().toLowerCase() == name;
      if (!same(author) && !lines.any(same)) continue;
      if (item['all'] == true) return null;
      if (same(author)) author = '';
      lines.removeWhere(same);
    }
    return _Post.from(post, author: author, text: lines.join('\n'));
  }

  Future<void> _setCount(int count) async {
    await sp.setInt(_countKey, count);
    if (mounted) await _collect();
  }

  void _openImages(List<String> images, int first) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: 'kid'),
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
            ),
            body: PageView(
              controller: PageController(initialPage: first),
              children: [
                for (final url in images)
                  InteractiveViewer(child: Center(child: Image.network(url))),
              ],
            ),
          ),
        ),
      );

  /// The chosen colour, lighter, so a post stands out from the background.
  Color? get _cardColor {
    final color = background('bg_feed');
    return color == null ? null : Color.lerp(color, Colors.white, 0.5);
  }

  void _openSource(_Post post) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: 'kid'),
          builder: (_) => KidPage(
            url: Uri.parse(post.source.url)
                .replace(scheme: 'https')
                .toString(),
          ),
        ),
      );

  Widget _image(List<String> images, int i, {double? height, int hidden = 0}) =>
      GestureDetector(
        onTap: () => _openImages(images, i),
        child: Stack(
          children: [
            Image.network(
              images[i],
              width: double.infinity,
              height: height,
              fit: height == null ? BoxFit.fitWidth : BoxFit.cover,
              errorBuilder: (_, __, ___) => SizedBox(height: height),
            ),
            if (hidden > 0)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black54,
                  child: Center(
                    child: Text(
                      '+$hidden',
                      style: const TextStyle(color: Colors.white, fontSize: 28),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  /// One picture full width; more are laid out as a grid of up to four.
  Widget _pictures(List<String> images) {
    if (images.length == 1) return _image(images, 0);
    final shown = images.length > 4 ? 4 : images.length;
    Widget row(int from, int to) => Row(
          children: [
            for (var i = from; i < to; i++) ...[
              if (i > from) const SizedBox(width: 3),
              Expanded(
                child: _image(
                  images,
                  i,
                  height: 180,
                  hidden: i == 3 ? images.length - 4 : 0,
                ),
              ),
            ],
          ],
        );
    return Column(
      children: [
        row(0, shown == 2 ? 2 : shown - 2),
        if (shown > 2) ...[const SizedBox(height: 3), row(shown - 2, shown)],
      ],
    );
  }

  Widget _card(_Post post) {
    final name = post.source.displayName();
    return Card(
      key: ValueKey(post.key),
      color: _cardColor,
      margin: const EdgeInsets.only(bottom: 8),
      shape: const RoundedRectangleBorder(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFF1877F2),
              foregroundColor: Colors.white,
              child: Text(name.isEmpty ? '?' : name.characters.first),
            ),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              [post.author, post.time].where((s) => s.isNotEmpty).join(' • '),
            ),
            onTap: () => _openSource(post),
          ),
          if (post.text.isNotEmpty) _PostText(post.text),
          if (!_noImages && post.images.isNotEmpty) _pictures(post.images),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('كل المنشورات'),
            actions: [
              PopupMenuButton<int>(
                tooltip: 'عدد المنشورات من كل رابط',
                icon: const Icon(Icons.format_list_numbered),
                initialValue: _count,
                onSelected: _setCount,
                itemBuilder: (_) => [
                  for (final n in const [1, 2, 3, 5, 8, 10, 15, 20])
                    PopupMenuItem(value: n, child: Text('$n من كل رابط')),
                ],
              ),
              IconButton(
                tooltip: 'تحديث',
                icon: const Icon(Icons.refresh),
                onPressed: () => _collect(),
              ),
            ],
          ),
          body: Stack(
            children: [
              // The page being read sits under the list: it must be laid out.
              WebViewWidget(controller: _web),
              Positioned.fill(
                child: ColoredBox(
                  color: background('bg_feed') ??
                      Theme.of(context).scaffoldBackgroundColor,
                  child: RefreshIndicator(
                    //returns at once: the bar at the top shows the progress
                    onRefresh: () async => unawaited(_collect()),
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                      if (_status != null) ...[
                        const LinearProgressIndicator(),
                        ListTile(title: Text('جارٍ الجمع $_status')),
                      ],
                      if (_problem != null)
                        ListTile(title: Text(_problem!)),
                      for (final post in _posts) _card(post),
                      if (_status == null && _posts.isNotEmpty)
                        _end
                            ? const ListTile(title: Text('لا توجد منشورات أخرى'))
                            : TextButton(
                                onPressed: () => _collect(more: true),
                                child: const Text('تحميل المزيد'),
                              ),
                      if (_status == null && _sources.isEmpty)
                        const ListTile(title: Text('لا توجد روابط محفوظة')),
                      if (_status == null && _empty.isNotEmpty)
                        ListTile(
                          subtitle: Text(
                            'تعذّرت قراءة منشورات: ${_empty.join('، ')}',
                          ),
                        ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

/// A long post is cut after a few lines, as on Facebook.
class _PostText extends StatefulWidget {
  const _PostText(this.text);

  final String text;

  @override
  State<_PostText> createState() => _PostTextState();
}

class _PostTextState extends State<_PostText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > 250 ||
        '\n'.allMatches(widget.text).length > 4;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.text,
            maxLines: long && !_open ? 5 : null,
            overflow: long && !_open ? TextOverflow.ellipsis : null,
          ),
          if (long)
            InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  _open ? 'عرض أقل' : 'عرض المزيد',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

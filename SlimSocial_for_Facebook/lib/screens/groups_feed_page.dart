import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:slimsocial_for_facebook/screens/blocked_words_page.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/hide_list_page.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/screens/settings_lock_page.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _sourcesKey = 'groups_sources';
const _postsKey = 'groups_posts';

const _extract = r'''
(function(){
  var out=[];
  document.querySelectorAll('div[role="feed"] > div').forEach(function(p){
    var a=p.querySelector('h2 a, h3 a, h4 a, h2 strong, h3 strong');
    if(!a || /اقتراحات قد تعجبك|Suggested for you/i.test(p.innerText)) return;
    var m=p.querySelector('[data-ad-preview="message"],[data-ad-comet-preview="message"]');
    var img=Array.from(p.querySelectorAll('img')).find(function(i){return i.width>200&&i.src.indexOf('https')==0;});
    var l=p.querySelector('a[href*="/posts/"],a[href*="/permalink/"]');
    var t=l?(l.getAttribute('aria-label')||l.innerText):'';
    var text=m?m.innerText:'';
    if(text||img) out.push({author:a.innerText,text:text,image:img?img.src:'',link:l?l.href.split('?')[0]:'',time:t});
  });
  return JSON.stringify(out);
})()
''';

/// Approximate age in minutes from labels such as "3h" or "٥ د".
int? _age(String label) {
  var s = label;
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  final m = RegExp(r'(\d+)\s*(mins?|m\b|hrs?|h\b|d|w|دقيقة|دقائق|د|ساعة|ساعات|س|يوم|أيام|ي|أسبوع|أ)')
      .firstMatch(s);
  if (m == null) return null;
  final u = m[2]!;
  final unit = u.startsWith('m') || u.startsWith('د')
      ? 1
      : u.startsWith('h') || u.startsWith('س')
          ? 60
          : u.startsWith('w') || u.startsWith('أس') || u == 'أ'
              ? 10080
              : 1440;
  return int.parse(m[1]!) * unit;
}

List<Map<String, dynamic>> _load(String key) =>
    (jsonDecode(sp.getString(key) ?? '[]') as List)
        .cast<Map<String, dynamic>>();

WebViewController _browser() => WebViewController()
  ..setJavaScriptMode(JavaScriptMode.unrestricted)
  ..setUserAgent(kFirefoxUserAgent)
  ..setNavigationDelegate(
    NavigationDelegate(
      onNavigationRequest: (r) => r.url.startsWith('https://')
          ? NavigationDecision.navigate
          : NavigationDecision.prevent,
    ),
  );

class GroupsFeedPage extends StatefulWidget {
  const GroupsFeedPage({this.kid = false, super.key});

  /// Read-only: nothing opens, nothing can be added, leaving needs the PIN.
  final bool kid;


  @override
  State<GroupsFeedPage> createState() => _GroupsFeedPageState();
}

class _GroupsFeedPageState extends State<GroupsFeedPage> {
  final _web = _browser();
  final _sources = _load(_sourcesKey);
  var _posts = _load(_postsKey);
  String? _status;
  String? _filter;
  String _query = '';

  Future<void> _refresh() async {
    if (_status != null) return;
    final failed = <String>[];
    for (final source in List.of(_sources)) {
      final name = source['name'] as String;
      if (!mounted) return;
      setState(() => _status = 'جارٍ تحديث $name…');
      final found = <String, Map<String, dynamic>>{};
      try {
        await _web.loadRequest(
          Uri.parse('${source['url']}?sorting_setting=CHRONOLOGICAL'),
        );
        await Future<void>.delayed(const Duration(seconds: 6));
        for (var i = 0; i < 5 && mounted; i++) {
          var raw = await _web.runJavaScriptReturningResult(_extract) as String;
          var data = jsonDecode(raw);
          if (data is String) data = jsonDecode(data);
          for (final p in (data as List).cast<Map<String, dynamic>>()) {
            found.putIfAbsent('${p['author']}|${p['text']}|${p['image']}', () {
              final rank = found.length;
              return {
                ...p,
                'group': name,
                'url': p['link'] == '' ? source['url'] : p['link'],
                'age': _age(p['time'] as String) ?? (rank + 1) * 180,
              };
            });
          }
          await _web.runJavaScript('window.scrollBy(0, 1400)');
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      } catch (e) {
        debugPrint('groups feed: $e');
      }
      if (!mounted) return;
      if (found.isEmpty) {
        failed.add(name);
      } else {
        _posts = [
          ..._posts.where((p) => p['group'] != name),
          ...found.values,
        ]..sort((a, b) => (a['age'] as int).compareTo(b['age'] as int));
        await sp.setString(_postsKey, jsonEncode(_posts));
      }
    }
    if (!mounted) return;
    setState(() => _status = null);
    if (failed.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'لم تُقرأ منشورات: ${failed.join('، ')}. تأكد من تسجيل الدخول وعضويتك.',
          ),
        ),
      );
    }
  }

  Future<void> _save() async {
    await sp.setString(_sourcesKey, jsonEncode(_sources));
    await sp.setString(_postsKey, jsonEncode(_posts));
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة مجموعة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'اسم المجموعة'),
            ),
            TextField(
              controller: url,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رابط المجموعة'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final m = RegExp(r'facebook\.com/groups/([\w.\-]+)').firstMatch(url.text);
    final label = name.text.trim().isEmpty ? m?.group(1) : name.text.trim();
    if (m == null || _sources.any((s) => s['name'] == label)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('استخدم رابطاً بصيغة facebook.com/groups/... واسماً غير مكرر'),
        ),
      );
      return;
    }
    _sources.add({
      'name': label,
      'url': 'https://www.facebook.com/groups/${m[1]}/',
    });
    await _save();
  }

  void _remove(String name) {
    _sources.removeWhere((s) => s['name'] == name);
    _posts.removeWhere((p) => p['group'] == name);
    _filter = null;
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _posts
        .where((p) => _filter == null || p['group'] == _filter)
        .where((p) => '${p['author']} ${p['text']}'.contains(_query))
        .where((p) => !hasBlockedWord('${p['author']} ${p['text']}'))
        .where(
          (p) => !hideList().any(
            (h) =>
                h['all'] == true &&
                '${p['author']} ${p['text']}'.contains(h['t'] as String),
          ),
        )
        .toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مجموعاتي'),
          automaticallyImplyLeading: !widget.kid,
          actions: [
            if (widget.kid)
              IconButton(
                tooltip: 'خروج ولي الأمر',
                icon: const Icon(Icons.lock),
                onPressed: () async {
                  if (!await unlockSettingsIfNeeded(context)) return;
                  await sp.setBool('kid_mode', false);
                  if (!context.mounted) return;
                  await Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(builder: (_) => const HomePage()),
                  );
                },
              ),
            IconButton(
              tooltip: 'تحديث',
              icon: const Icon(Icons.refresh),
              onPressed: _status == null ? _refresh : null,
            ),
            if (!widget.kid)
            IconButton(
              tooltip: 'إضافة مجموعة',
              icon: const Icon(Icons.add),
              onPressed: _status == null ? _add : null,
            ),
          ],
        ),
        // The WebView stays laid out underneath so Facebook renders its posts.
        body: Stack(
          children: [
            WebViewWidget(controller: _web),
            Positioned.fill(
              child: Material(
                child: Column(
                  children: [
                    if (_status != null) ...[
                      const LinearProgressIndicator(),
                      Text(_status!),
                    ],
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'بحث في المنشورات',
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final s in _sources)
                          InputChip(
                            label: Text(s['name'] as String),
                            selected: _filter == s['name'],
                            onSelected: (on) => setState(
                              () => _filter = on ? s['name'] as String : null,
                            ),
                            onDeleted: _status == null && !widget.kid
                                ? () => _remove(s['name'] as String)
                                : null,
                          ),
                      ],
                    ),
                    Expanded(
                      child: shown.isEmpty
                          ? const Center(
                              child: Text('أضف مجموعاتك ثم اضغط تحديث'),
                            )
                          : ListView.builder(
                              itemCount: shown.length,
                              // Follows the text size chosen in Settings.
                              itemBuilder: (context, i) => MediaQuery(
                                data: MediaQuery.of(context).copyWith(
                                  textScaler: TextScaler.linear(
                                    PrefController.getTextZoom() / 100,
                                  ),
                                ),
                                child: _card(shown[i]),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> p) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: InkWell(
          // Opens in the app's own feed page so every setting applies.
          onTap: widget.kid ? null : () {
            ProviderScope.containerOf(context)
                .read(fbWebViewProvider.notifier)
                .updateUrl(p['url'] as String);
            Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const HomePage()),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                title: Text(p['author'] as String),
                subtitle: Text('${p['group']}  ${p['time']}'),
              ),
              if (p['text'] != '')
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    p['text'] as String,
                    maxLines: 8,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (p['image'] != '')
                Image.network(
                  p['image'] as String,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      );
}

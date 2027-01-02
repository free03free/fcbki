import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';

// Only the desktop layout lists the groups as ordinary links.
const kDesktopAgent =
    'Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0';

const kCollectPlaces = r'''
(function(){
  var out=[], path=location.pathname;
  var groups=/^\/groups(\/|$)/.test(path), pages=/^\/pages(\/|$)/.test(path);
  if(!groups && !pages) return '[]';
  var root=pages?document.querySelector('[role="main"]'):document;
  if(!root) return '[]';
  var skip=/^(pages|groups|watch|marketplace|gaming|events|friends|messages|notifications|help|settings|privacy|policies|bookmarks|saved|memories|ads|business|reel|reels|stories|search|login|home\.php|photo|photo\.php|story\.php|permalink\.php|hashtag|sharer|share|me|latest)$/i;
  root.querySelectorAll('a[href]').forEach(function(a){
    if(!/(^|\.)facebook\.com$/.test(a.hostname)) return;
    var url='', m;
    if(groups){
      m=a.pathname.match(/^\/groups\/([^\/]+)\/?$/);
      if(m && !/^(joins|feed|discover|create|notifications|search)$/.test(m[1])) url='https://www.facebook.com/groups/'+m[1]+'/';
    } else if(a.pathname==='/profile.php'){
      m=a.search.match(/[?&]id=(\d+)/);
      if(m) url='https://www.facebook.com/profile.php?id='+m[1];
    } else {
      m=a.pathname.match(/^\/(p\/[^\/]+|pages\/[^\/]+\/\d+|[A-Za-z0-9.]{3,})\/?$/);
      if(m && !skip.test(m[1])) url='https://www.facebook.com/'+m[1]+'/';
    }
    if(!url) return;
    var name=(a.getAttribute('aria-label')||a.innerText||'').split('\n')[0].trim();
    if(/^(عرض المجموعة|زيارة المجموعة|View group|Visit|إعجاب|أعجبني|متابعة|مراسلة|Like|Liked|Follow|Following|Message)$/i.test(name)) name='';
    var i=a.querySelector('image,img');
    out.push({url:url,name:name,image:i?(i.getAttribute('xlink:href')||i.src||''):''});
  });
  window.scrollTo(0,document.documentElement.scrollHeight);
  return JSON.stringify(out);
})()''';

/// Reads the groups and pages of the signed-in account and adds the chosen
/// ones to "my groups".
class ImportGroupsPage extends StatefulWidget {
  const ImportGroupsPage({super.key});

  @override
  State<ImportGroupsPage> createState() => _ImportGroupsPageState();
}

class _ImportGroupsPageState extends State<ImportGroupsPage> {
  late final WebViewController _web;
  Timer? _timer;

  /// Address of a group or page to its name and picture address.
  final _found = <String, Map<String, String>>{};
  final _chosen = <String>{};
  final _saved = PrefController.getGroupLinks().map((l) => _key(l.url)).toSet();

  /// False while Facebook's page is showing, true for the checklist.
  bool _choosing = false;
  bool _saving = false;

  /// True while reading pages, false while reading groups.
  bool _pages = false;

  static const _groupsList = 'https://www.facebook.com/groups/joins/';
  static const _pagesList = 'https://www.facebook.com/pages/?category=liked';

  /// Ignores a trailing slash when comparing with what is already saved.
  static String _key(String url) => url.replaceAll(RegExp(r'/+$'), '');

  void _show(bool pages) {
    setState(() {
      _pages = pages;
      _choosing = false;
    });
    _web.loadRequest(Uri.parse(pages ? _pagesList : _groupsList));
  }

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(kDesktopAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => !r.isMainFrame ||
                  kPermittedHostnamesFb.any(Uri.parse(r.url).host.endsWith)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(Uri.parse(_groupsList));
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _collect());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _collect() async {
    if (_choosing) return;
    try {
      var data = jsonDecode(
        '${await _web.runJavaScriptReturningResult(kCollectPlaces)}',
      );
      if (data is String) data = jsonDecode(data);
      for (final item in (data as List).cast<Map<String, dynamic>>()) {
        final group = _found.putIfAbsent(
          item['url'] as String,
          () => {'name': '', 'image': ''},
        );
        for (final key in ['name', 'image']) {
          if (group[key]!.isEmpty) group[key] = item[key] as String;
        }
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('import groups: $e');
    }
  }

  static bool _isGroup(String url) => url.contains('/groups/');

  /// What was found of the kind now showing. Choices of both kinds are kept.
  List<String> get _ids => _found.keys
      .where((id) => _isGroup(id) != _pages && _found[id]!['name']!.isNotEmpty)
      .toList();

  Future<void> _add() async {
    setState(() => _saving = true);
    final links = PrefController.getGroupLinks();
    for (final id in _chosen) {
      final group = _found[id]!;
      links.add(NamedFbLink.custom(customName: group['name'], url: id));
      await LinkIcons.save(id, group['image']!);
    }
    await PrefController.saveGroupLinks(links);
    if (!mounted) return;
    showToast('تمت إضافة ${_chosen.length}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ids = _ids;
    final fresh = ids.where((id) => !_saved.contains(_key(id))).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_pages ? 'صفحاتك' : 'مجموعاتك'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              style: SegmentedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surface,
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('المجموعات')),
                ButtonSegment(value: true, label: Text('الصفحات')),
              ],
              selected: {_pages},
              onSelectionChanged: (s) => _show(s.first),
            ),
          ),
        ),
        actions: [
          if (_choosing)
            IconButton(
              tooltip: 'تحديد الكل',
              icon: const Icon(Icons.select_all),
              onPressed: () => setState(() => _chosen.addAll(fresh)),
            ),
        ],
      ),
      body: _saving
          ? const Center(child: CircularProgressIndicator())
          : _choosing
              ? ListView(
                  children: [
                    for (final id in ids)
                      CheckboxListTile(
                        title: Text(_found[id]!['name']!),
                        value: _saved.contains(_key(id)) || _chosen.contains(id),
                        // Already added ones are removed from the list itself.
                        onChanged: _saved.contains(_key(id))
                            ? null
                            : (on) => setState(
                                  () => on!
                                      ? _chosen.add(id)
                                      : _chosen.remove(id),
                                ),
                      ),
                  ],
                )
              : WebViewWidget(controller: _web),
      bottomNavigationBar: _saving
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: _choosing
                      ? (_chosen.isEmpty ? null : _add)
                      : (ids.isEmpty
                          ? null
                          : () => setState(() => _choosing = true)),
                  child: Text(
                    _choosing
                        ? 'إضافة المحدد (${_chosen.length})'
                        : 'اختيار من القائمة (${ids.length})',
                  ),
                ),
              ),
            ),
    );
  }
}

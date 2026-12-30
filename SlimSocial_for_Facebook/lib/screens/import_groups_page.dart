import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';

// Only the desktop layout lists the groups as ordinary links.
const _kDesktopAgent =
    'Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0';

const _kCollect = r'''
(function(){
  var out=[];
  document.querySelectorAll('a[href*="/groups/"]').forEach(function(a){
    var m=a.pathname.match(/^\/groups\/([^\/]+)\/?$/);
    if(!m || /^(joins|feed|discover|create|notifications|search)$/.test(m[1])) return;
    var name=(a.getAttribute('aria-label')||a.innerText||'').split('\n')[0].trim();
    if(/^(عرض المجموعة|زيارة المجموعة|View group|Visit)$/i.test(name)) name='';
    var i=a.querySelector('image,img');
    out.push({id:m[1],name:name,image:i?(i.getAttribute('xlink:href')||i.src||''):''});
  });
  window.scrollTo(0,document.documentElement.scrollHeight);
  return JSON.stringify(out);
})()''';

/// Reads the groups the signed-in account belongs to and adds the chosen ones
/// to "my groups".
class ImportGroupsPage extends StatefulWidget {
  const ImportGroupsPage({super.key});

  @override
  State<ImportGroupsPage> createState() => _ImportGroupsPageState();
}

class _ImportGroupsPageState extends State<ImportGroupsPage> {
  late final WebViewController _web;
  Timer? _timer;

  /// Group id to its name and picture address.
  final _found = <String, Map<String, String>>{};
  final _chosen = <String>{};
  final _saved = PrefController.getGroupLinks().map((l) => l.url).toSet();

  /// False while Facebook's page is showing, true for the checklist.
  bool _choosing = false;
  bool _saving = false;

  String _url(String id) => 'https://www.facebook.com/groups/$id/';

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_kDesktopAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => !r.isMainFrame ||
                  kPermittedHostnamesFb.any(Uri.parse(r.url).host.endsWith)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(Uri.parse('https://www.facebook.com/groups/joins/'));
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
        '${await _web.runJavaScriptReturningResult(_kCollect)}',
      );
      if (data is String) data = jsonDecode(data);
      for (final item in (data as List).cast<Map<String, dynamic>>()) {
        final group = _found.putIfAbsent(
          item['id'] as String,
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

  List<String> get _ids =>
      _found.keys.where((id) => _found[id]!['name']!.isNotEmpty).toList();

  Future<void> _add() async {
    setState(() => _saving = true);
    final links = PrefController.getGroupLinks();
    for (final id in _chosen) {
      final group = _found[id]!;
      links.add(NamedFbLink.custom(customName: group['name'], url: _url(id)));
      await LinkIcons.save(_url(id), group['image']!);
    }
    await PrefController.saveGroupLinks(links);
    if (!mounted) return;
    showToast('تمت إضافة ${_chosen.length}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ids = _ids;
    final fresh = ids.where((id) => !_saved.contains(_url(id))).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_choosing ? 'اختر المجموعات' : 'مجموعات حسابك'),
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
                        value: _saved.contains(_url(id)) || _chosen.contains(id),
                        // Already added ones are removed from the list itself.
                        onChanged: _saved.contains(_url(id))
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
                        : 'اختيار من المجموعات (${ids.length})',
                  ),
                ),
              ),
            ),
    );
  }
}

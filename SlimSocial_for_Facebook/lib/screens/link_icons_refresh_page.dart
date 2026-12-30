import 'dart:async';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Opens every saved Facebook link in turn and replaces its picture. A link
/// whose picture cannot be fetched keeps the old one.
class LinkIconsRefreshPage extends StatefulWidget {
  const LinkIconsRefreshPage({super.key});

  @override
  State<LinkIconsRefreshPage> createState() => _LinkIconsRefreshPageState();
}

class _LinkIconsRefreshPageState extends State<LinkIconsRefreshPage> {
  final _links = [
    ...PrefController.getCustomPublicLinks(),
    ...PrefController.getGroupLinks(),
  ]
      .where((l) => Uri.tryParse(l.url)?.host.endsWith('facebook.com') ?? false)
      .toList();

  WebViewController? _web;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    var updated = 0;
    for (var i = 0; i < _links.length; i++) {
      if (!mounted) return;
      final loaded = Completer<void>();
      // A new view per link, so a late event cannot belong to the last one.
      final web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setUserAgent(PrefController.getUserAgent())
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (r) =>
                !r.isMainFrame || Uri.parse(r.url).host.endsWith('facebook.com')
                    ? NavigationDecision.navigate
                    : NavigationDecision.prevent,
            onPageFinished: (_) {
              if (!loaded.isCompleted) loaded.complete();
            },
          ),
        )
        ..loadRequest(Uri.parse(_links[i].url).replace(scheme: 'https'));
      setState(() {
        _web = web;
        _index = i;
      });
      await loaded.future.timeout(const Duration(seconds: 30), onTimeout: () {});
      if (!mounted) return;
      if (await LinkIcons.capture(web, _links[i].url, force: true)) updated++;
    }
    if (!mounted) return;
    showToast('تم تحديث $updated من ${_links.length}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _links.isEmpty
              ? 'تحديث الصور'
              : 'تحديث الصور ${_index + 1}/${_links.length}',
        ),
      ),
      // Shown so the page is laid out, but nothing on it can be tapped.
      body: web == null
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(
              child: WebViewWidget(key: ObjectKey(web), controller: web),
            ),
    );
  }
}

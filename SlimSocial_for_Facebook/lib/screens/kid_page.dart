import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/control_center_page.dart';
import 'package:slimsocial_for_facebook/screens/hide_list_page.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/screens/settings_lock_page.dart';
import 'package:slimsocial_for_facebook/utils/ad_filter.dart';
import 'package:slimsocial_for_facebook/utils/js.dart';
import 'package:slimsocial_for_facebook/utils/suggestions_filter.dart';
import 'package:slimsocial_for_facebook/utils/video_block.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _kKidScript = r'''
window.slimKid=window.slimKid||(function(){
  var raf, box;
  function scroller(){
    if(box && box.isConnected) return box;
    var n=document.elementFromPoint(innerWidth/2,innerHeight/2);
    while(n && n!==document.body && n!==document.documentElement){
      if(n.scrollHeight>n.clientHeight+5 && /auto|scroll/.test(getComputedStyle(n).overflowY)) return box=n;
      n=n.parentElement;
    }
    return document.scrollingElement;
  }
  function stop(){cancelAnimationFrame(raf);}
  return {
    stop:stop,
    drag:function(d,w){scroller().scrollTop+=d*innerWidth/w;},
    fling:function(v,w){
      stop();
      var s=v*innerWidth/w, last=performance.now();
      raf=requestAnimationFrame(function step(now){
        var dt=Math.max(0,now-last); last=now;
        scroller().scrollTop+=s*dt/1000;
        s*=Math.pow(0.998,dt);
        if(Math.abs(s)>30) raf=requestAnimationFrame(step);
      });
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
class KidPage extends StatefulWidget {
  const KidPage({super.key});

  @override
  State<KidPage> createState() => _KidPageState();
}

class _KidPageState extends State<KidPage> {
  late final WebViewController _web;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(PrefController.getUserAgent())
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final uri = Uri.parse(r.url);
            return uri.scheme == 'https' &&
                    (uri.host == 'facebook.com' ||
                        uri.host.endsWith('.facebook.com'))
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) => _run(kBlockVideosScript),
          // Anything that leaves the feed is sent straight back.
          onUrlChange: (change) {
            final path = Uri.tryParse(change.url ?? '')?.path ?? '';
            if (path.isEmpty ||
                kFeedPaths.contains(path) ||
                path.contains('login') ||
                path.contains('checkpoint')) return;
            _web.loadRequest(Uri.parse(PrefController.getHomePage()));
          },
          onPageFinished: (_) async {
            await _run(kBlockVideosScript);
            await _run(kHideSuggestionsScript);
            await _run(
              adFilterScript(
                placeholderText: 'ad_removed'.tr(),
                extraLabels: ['sponsored_keyword_fb'.tr()],
              ),
            );
            await _run(CustomJs.removeAdsObserver);
            await _run(hideListScript());
            await _run(controlScript());
          },
        ),
      )
      ..loadRequest(Uri.parse(PrefController.getHomePage()));
  }

  Future<void> _run(String? js) async {
    if (js == null) return;
    try {
      await _web.runJavaScript(js);
    } catch (e) {
      debugPrint('kid page: $e');
    }
  }

  void _scroll(String call) => _run('$_kKidScript;window.slimKid.$call;');

  Future<void> _leave() async {
    if (!await unlockSettingsIfNeeded(context)) return;
    await sp.setBool('kid_mode', false);
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HomePage()),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('SlimSocial'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () =>
                  _web.loadRequest(Uri.parse(PrefController.getHomePage())),
            ),
            IconButton(icon: const Icon(Icons.lock), onPressed: _leave),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _web),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragDown: (_) => _scroll('stop()'),
                  onVerticalDragUpdate: (d) =>
                      _scroll('drag(${-d.delta.dy},${box.maxWidth})'),
                  onVerticalDragEnd: (d) => _scroll(
                    'fling(${-(d.primaryVelocity ?? 0)},${box.maxWidth})',
                  ),
                  // Only "see more" is ever passed on to the page.
                  onTapUp: (d) => _scroll(
                    'more(${d.localPosition.dx},${d.localPosition.dy},${box.maxWidth})',
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

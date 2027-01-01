import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:webview_flutter/webview_flutter.dart';

// A group has no profile picture, so its cover stands for it. A page or
// profile has a roughly square one near the top.
const _kFindIcon = r'''
(function(){
  var group=/^\/groups\//.test(location.pathname);
  var found=Array.from(document.querySelectorAll('img,image')).find(function(e){
    var src=e.currentSrc||e.src||e.getAttribute('xlink:href')||'';
    var r=e.getBoundingClientRect(), top=r.top+scrollY;
    if(!/^https:\/\/[^\/]*(scontent|fbcdn)/.test(src) || top>innerHeight*0.7) return false;
    if(group) return r.width>=innerWidth*0.6 && r.height>=80;
    return r.width>=72 && r.width<=innerWidth*0.6 && Math.abs(r.width-r.height)<8;
  });
  if(found) return found.currentSrc||found.src||found.getAttribute('xlink:href');
  var og=document.querySelector('meta[property="og:image"]');
  return og?og.content:'';
})()''';

/// Pictures of the saved public links, taken from the page when it is opened.
/// The picture itself is kept, because Facebook's image addresses expire.
class LinkIcons {
  const LinkIcons._();

  static const showKey = 'show_link_icons';

  /// The link just tapped, until the feed screen has loaded it.
  static String? pending;

  static bool get shown => sp.getBool(showKey) ?? true;

  // Kid mode opens a saved http link as https: both share one picture.
  static String _key(String link) =>
      'link_icon:${link.replaceFirst(RegExp('^http:'), 'https:')}';

  // The same bytes are handed out again, so Flutter reuses the decoded
  // picture instead of decoding it on every scroll.
  static final Map<String, (String, Uint8List)> _decoded = {};

  static Uint8List? of(String link) {
    final key = _key(link);
    final data = sp.getString(key);
    if (data == null) return null;
    final known = _decoded[key];
    if (known != null && known.$1 == data) return known.$2;
    final bytes = base64Decode(data);
    _decoded[key] = (data, bytes);
    return bytes;
  }

  /// Downloads [src] and keeps it as the picture of [link].
  static Future<bool> save(String link, String src) async {
    if (!src.startsWith('https://')) return false;
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(src));
      final response = await request.close();
      if (response.statusCode != 200) return false;
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.length > 500 * 1024) return false;
      await sp.setString(_key(link), base64Encode(bytes));
      return true;
    } catch (e) {
      debugPrint('link icon: $e');
      return false;
    } finally {
      client.close();
    }
  }

  /// Fetches a picture only for a link that has none, unless [force] is set.
  /// True when a picture was saved.
  static Future<bool> capture(
    WebViewController web,
    String link, {
    bool force = false,
  }) async {
    if (!shown || (!force && sp.containsKey(_key(link)))) return false;
    try {
      final page = await web.currentUrl();
      if (!(Uri.tryParse(page ?? '')?.host.endsWith('facebook.com') ?? false)) {
        return false;
      }
      // Images appear some time after the page reports it has loaded.
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (await web.currentUrl() != page) return false;
        var src = '${await web.runJavaScriptReturningResult(_kFindIcon)}';
        if (src.startsWith('"')) src = jsonDecode(src) as String;
        if (!src.startsWith('https://')) continue;
        return await save(link, src);
      }
    } catch (e) {
      debugPrint('link icon: $e');
    }
    return false;
  }
}

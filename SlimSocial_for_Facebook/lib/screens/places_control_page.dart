import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

/// Saved groups and pages open with no way to tap anything but photos.
const kReadOnlyKey = 'gp_readonly';

bool readOnlyPlaces() => sp.getBool(kReadOnlyKey) ?? false;

const _items = {
  'composer': 'مربع الكتابة والنشر',
  'react': 'الإعجاب والتعليق والمشاركة',
  'follow': 'أزرار المتابعة والمراسلة والانضمام والدعوة',
  'tabs': 'أقسام المجموعة أو الصفحة (الصور، حول، ريلز)',
  'sort': 'فرز المنشورات',
  'images': 'صور المنشورات',
};

bool _hidden(String key) => sp.getBool('gp_$key') ?? false;

/// Null when nothing is switched off. Acts on groups and pages, not the feed.
String? placesScript() {
  final on = _items.keys.where(_hidden).toList();
  if (on.isEmpty) return null;
  return '''
(function(on){
  if(window.slimPlaces) return;
  window.slimPlaces=true;
  var words={
    composer:/^(اكتب شي|بم تفكر|بمَ تفكر|انشر تحديث|استطلاع رأي|شعور\$|صورة\$|write something|what's on your mind|create a post)/i,
    react:/^(أعجبني|إعجاب|تعليق|التعليق|اكتب تعليق|مشاركة|like|comment|share)(\$|[ ,،.…])/i,
    follow:/^(متابعة|تتابعه|إلغاء المتابعة|مراسلة|راسلنا|انضمام|الانضمام|دعوة|follow|following|message|join|invite)/i,
    sort:/^(فرز|sort)/i
  };
  function off(n){n.style.setProperty('display','none','important');}
  // The whole control: its button, or the small box around the words.
  function control(e,max){
    var b=e.closest('[role="button"],button,a');
    if(b && b.offsetHeight<=max) return b;
    while(e.parentElement && e.parentElement!==document.body &&
          e.parentElement.getAttribute('data-type')!=='vscroller' &&
          e.parentElement.offsetHeight<=max &&
          e.parentElement.textContent.trim()===e.textContent.trim()) e=e.parentElement;
    return e;
  }
  function run(){
    if(/^\\/(home\\.php)?\$/.test(location.pathname)) return;
    if(on.indexOf('tabs')>=0)
      document.querySelectorAll('[role="tablist"],[role="tab"]').forEach(off);
    if(on.indexOf('images')>=0)
      document.querySelectorAll('div[data-tracking-duration-id] img,div[role="article"] img')
        .forEach(function(i){i.style.setProperty('visibility','hidden','important');});
    document.querySelectorAll('span,div,[aria-label]').forEach(function(e){
      var a=(e.getAttribute('aria-label')||'').trim();
      var t=e.children.length?'':e.textContent.replace(/[\\u200E\\u200F\\uE000-\\uF8FF]/g,'').trim();
      // Short labels only, so a post that starts with these words stays.
      var s=a||t;
      if(!s || s.length>40) return;
      on.forEach(function(k){
        if(words[k] && words[k].test(s)) off(control(e,70));
      });
    });
  }
  var timer;
  new MutationObserver(function(){
    if(!timer) timer=setTimeout(function(){timer=0;run();},100);
  }).observe(document.documentElement,{childList:true,subtree:true});
  run();
})(${jsonEncode(on)});
''';
}

class PlacesControlPage extends StatefulWidget {
  const PlacesControlPage({super.key});

  @override
  State<PlacesControlPage> createState() => _PlacesControlPageState();
}

class _PlacesControlPageState extends State<PlacesControlPage> {
  Future<void> _set(Iterable<String> keys, bool value) async {
    for (final key in keys) {
      await sp.setBool(key, value);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final keys = [kReadOnlyKey, for (final k in _items.keys) 'gp_$k'];
    // "Clean" keeps the pictures: it is for reading, not for hiding content.
    final clean = keys.where((k) => k != 'gp_images');
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تحكم المجموعات والصفحات')),
        body: ListView(
          children: [
            SwitchListTile(
              title: const Text('الوضع الصافي'),
              subtitle: const Text('قراءة فقط مع إخفاء الأزرار'),
              value: clean.every((k) => sp.getBool(k) ?? false),
              onChanged: (v) => _set(clean, v),
            ),
            const Divider(),
            SwitchListTile(
              title: const Text('قراءة وتصفح فقط'),
              subtitle: const Text(
                'لا يعمل أي ضغط إلا مجموعة الصور و"عرض المزيد"',
              ),
              value: readOnlyPlaces(),
              onChanged: (v) => _set([kReadOnlyKey], v),
            ),
            const ListTile(title: Text('إخفاء')),
            for (final item in _items.entries)
              SwitchListTile(
                title: Text(item.value),
                value: _hidden(item.key),
                onChanged: (v) => _set(['gp_${item.key}'], v),
              ),
          ],
        ),
      ),
    );
  }
}

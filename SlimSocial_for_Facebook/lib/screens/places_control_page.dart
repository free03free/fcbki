import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';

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
  'comment': 'مربع كتابة التعليق',
  'dots': 'أزرار النقاط الثلاث (...)',
  'members': 'صور الأعضاء',
};

bool _hidden(String key) => sp.getBool('gp_$key') ?? false;

/// Null when nothing is switched off. Acts on groups and pages, not the feed.
String? placesScript() {
  final on = _items.keys.where(_hidden).toList();
  if (on.isEmpty) return null;
  return '''
$kWatchScript
(function(on){
  if(window.slimPlaces) return;
  window.slimPlaces=true;
  var words={
    composer:/^(اكتب شي|بم تفكر|بمَ تفكر|انشر تحديث|استطلاع رأي|منشور مجهول|شعور\$|صورة\$|write something|what's on your mind|create a post|anonymous post)/i,
    comment:/^(اكتب تعليق|write a (public )?comment)/i,
    tabs:/^(مقاطع الفيديو|الإعلامات|المناسبات|الصور|حول|ريلز|الملفات|المنشورات المميزة|videos|announcements|events|photos|about|reels|files)\$/i,
    react:/^(أعجبني|إعجاب|تعليق|التعليق|اكتب تعليق|مشاركة|like|comment|share)(\$|[ ,،.…])/i,
    follow:/^(متابعة|تتابعه|إلغاء المتابعة|مراسلة|راسلنا|إرسال رسالة|انضمام|الانضمام|دعوة|حجز الآن|احجز|اتصال\$|اتصل|واتساب|تسوق الآن|عرض المتجر|follow|following|message|send message|join|invite|book now|call|whatsapp|shop now)/i,
    sort:/^(فرز|الأكثر ملاءمة|أحدث النشاطات|sort|most relevant)/i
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
  // A whole line, such as a comment box together with the picture beside it.
  // Never from something already hidden, and never a whole post: once its line
  // is hidden a box gets smaller, and each pass would take one more level.
  function row(e,max){
    if(!e.getClientRects().length) return null;
    while(e.parentElement && e.parentElement!==document.body &&
          e.parentElement.getAttribute('data-type')!=='vscroller' &&
          !e.parentElement.matches('[data-tracking-duration-id],[role="article"]') &&
          // Pictures may come along with the line, other words never.
          e.parentElement.textContent.trim()===e.textContent.trim() &&
          e.parentElement.offsetHeight<=max) e=e.parentElement;
    return e;
  }
  // "..." buttons: by their label, or a small button holding only an icon.
  function dots(){
    document.querySelectorAll('[role="button"],button,[aria-label]').forEach(function(e){
      if(!e.offsetParent || e.offsetWidth>130 || e.offsetHeight>60) return;
      if(e.querySelector('img,video')) return;
      // "Back" and "close" are icons too, but they are not "..." buttons.
      var nav='[aria-label="رجوع"],[aria-label="عودة"],[aria-label="السابق"],[aria-label="إغلاق"],[aria-label="Back"],[aria-label="Close"]';
      if(e.closest(nav) || e.querySelector(nav)) return;
      var a=(e.getAttribute('aria-label')||'').trim();
      var t=e.textContent.replace(/[\\s\\u200E\\u200F]/g,'');
      var labelled=/^(المزيد|مزيد من|خيارات|إجراءات|more\$|more options|actions)/i.test(a) && !/عرض المزيد/.test(t);
      var icon=t && /^([\\uE000-\\uF8FF]|[\\uDB80-\\uDBFF][\\uDC00-\\uDFFF]|[.…•⋯·])+\$/.test(t);
      if(labelled || icon) off(e);
    });
  }
  // A line of several small round pictures.
  function members(){
    var small=Array.from(document.querySelectorAll('img,[role="img"]')).filter(function(i){
      return i.offsetWidth>=18 && i.offsetWidth<=60 && Math.abs(i.offsetWidth-i.offsetHeight)<=4;
    });
    small.forEach(function(i){
      for(var n=i.parentElement,d=0;n && n!==document.body && d<4;n=n.parentElement,d++){
        if(n.offsetHeight>70) return;
        if(small.filter(function(x){return n.contains(x);}).length>=4){off(n);return;}
      }
    });
  }
  function run(){
    if(!window.slimPostsTab && /^\\/(home\\.php)?\$/.test(location.pathname)) return;
    // An open photo keeps its own buttons, or "back" loses the place.
    if(on.indexOf('dots')>=0 && !window.slimViewing) dots();
    if(on.indexOf('members')>=0) members();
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
      // An anonymous post's own header is not the button for writing one.
      if(/^(منشور مجهول|anonymous post)/i.test(s) &&
         e.closest('div[data-tracking-duration-id],div[role="article"]')) return;
      on.forEach(function(k){
        if(!words[k] || !words[k].test(s)) return;
        var n=k==='composer'||k==='comment'?row(e,90):control(e,70);
        if(n) off(n);
      });
    });
  }
  window.slimWatch(run,300);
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

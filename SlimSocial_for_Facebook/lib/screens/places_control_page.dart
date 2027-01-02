import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';

/// Saved groups and pages open with no way to tap anything but photos.
const kReadOnlyKey = 'gp_readonly';

/// A faint "Facebook" where the comment box was, instead of a blank gap.
const kCommentMarkKey = 'comment_mark';

const _kMarkText = 'comment_mark_text';
const _kMarkInk = 'comment_mark_ink';
const _kMarkBack = 'comment_mark_back';

const _markColors = [
  Color(0xFF355CA8),
  Color(0xFF000000),
  Color(0xFF757575),
  Color(0xFFD32F2F),
  Color(0xFF2E7D32),
  Color(0xFF6A1B9A),
  Color(0xFFF57C00),
  Color(0xFFE3F2FD),
  Color(0xFFFFF8E1),
  Color(0xFFFFFFFF),
];

String _markText() {
  final text = sp.getString(_kMarkText)?.trim() ?? '';
  return text.isEmpty ? 'Facebook' : text;
}

/// A stored colour as CSS, or [fallback] when none was chosen.
String _css(String key, int alpha, String fallback) {
  final value = sp.getInt(key);
  if (value == null) return fallback;
  final rgb = (value & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  return '#$rgb${alpha.toRadixString(16).padLeft(2, '0')}';
}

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

/// The mark's words and colours, as the page's scripts read them.
String _markLook() => jsonEncode({
      'text': _markText(),
      'ink': _css(_kMarkInk, 0x59, '#355ca838'),
      'back': _css(_kMarkBack, 0xFF, 'transparent'),
    });

/// Asks the posts screen to put the mark where each post's buttons were. Set
/// before the other scripts, so they leave those buttons' line in place.
/// Null when the mark is off.
String? postsMarkScript() =>
    _hidden('comment') && (sp.getBool(kCommentMarkKey) ?? false)
        ? 'window.slimPostsMark=${_markLook()};'
        : null;

/// Null when nothing is switched off. Acts on groups and pages, not the feed.
String? placesScript() {
  final on = _items.keys.where(_hidden).toList();
  if (on.isEmpty) return null;
  return '''
$kWatchScript
(function(on,mark,look){
  if(window.slimPlaces) return;
  window.slimPlaces=true;
  if(mark){
    var style=document.createElement('style');
    style.textContent='[data-slim-mark]::after{color:'+look.ink+';background:'+look.back+'}'+
      '[data-slim-mark]{visibility:hidden!important;position:relative!important}'+
      '[data-slim-mark] *{visibility:hidden!important}'+
      '[data-slim-mark]::after{content:attr(data-slim-mark);visibility:visible;position:absolute;left:0;top:0;right:0;bottom:0;'+
      'display:flex;align-items:center;justify-content:center;font:bold 22px sans-serif;overflow:hidden;white-space:nowrap}';
    (document.head||document.documentElement).appendChild(style);
  }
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
        if(k==='react' && window.slimPostsMark) return;
        var n=k==='composer'||k==='comment'?row(e,90):control(e,70);
        if(!n) return;
        // The mark keeps the box's place, so it needs a box tall enough.
        if(mark && k==='comment' && n.offsetHeight>=24) n.setAttribute('data-slim-mark',look.text);
        else off(n);
      });
    });
  }
  window.slimWatch(run,300);
  run();
})(${jsonEncode(on)},${sp.getBool(kCommentMarkKey) ?? false},${_markLook()});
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

  Future<void> _color(String key, Color? color) async {
    if (color == null) {
      await sp.remove(key);
    } else {
      await sp.setInt(key, color.value);
    }
    if (mounted) setState(() {});
  }

  /// The first circle returns to the default.
  Widget _colorRow(String title, String key) => ListTile(
        title: Text(title),
        subtitle: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in <Color?>[null, ..._markColors])
              GestureDetector(
                onTap: () => _color(key, c),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.grey,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: c ?? Colors.transparent,
                    child: sp.getInt(key) == c?.value
                        ? const Icon(Icons.check, color: Colors.grey)
                        : (c == null ? const Icon(Icons.block, size: 16) : null),
                  ),
                ),
              ),
          ],
        ),
      );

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
            SwitchListTile(
              title: const Text('علامة Facebook مكان مربع التعليق'),
              subtitle: const Text('تعمل مع إخفاء مربع كتابة التعليق'),
              value: sp.getBool(kCommentMarkKey) ?? false,
              onChanged: _hidden('comment')
                  ? (v) => _set([kCommentMarkKey], v)
                  : null,
            ),
            if (_hidden('comment') && (sp.getBool(kCommentMarkKey) ?? false)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextFormField(
                  initialValue: sp.getString(_kMarkText),
                  maxLength: 30,
                  decoration: const InputDecoration(
                    labelText: 'نص العلامة',
                    hintText: 'Facebook',
                  ),
                  onChanged: (v) => sp.setString(_kMarkText, v),
                ),
              ),
              _colorRow('لون النص', _kMarkInk),
              _colorRow('لون الخلفية', _kMarkBack),
            ],
          ],
        ),
      ),
    );
  }
}

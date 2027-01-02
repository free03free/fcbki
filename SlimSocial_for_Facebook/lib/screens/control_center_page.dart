import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';

const _page = {
  'likes': 'أزرار الإعجاب',
  'comments': 'التعليقات وأزرارها',
  'share': 'أزرار المشاركة',
  'stories': 'القصص',
  'composer': 'مربع كتابة منشور',
  'images': 'صور المنشورات',
  'anon': 'المنشورات بهوية مجهولة',
  'gone': 'المنشورات غير المتوفرة (هذا المحتوى غير متوفر الآن)',
  'tabs': 'شريط أقسام فيسبوك',
  'header': 'ترويسة فيسبوك: البحث والقائمة',
};

const _app = {
  'more': 'زر النقاط الثلاث (الإعدادات بضغطة مطولة على الشريط)',
  'home': 'زر الرئيسية',
  'title': 'اسم التطبيق',
  'top': 'القائمة: إلى الأعلى',
  'refresh': 'القائمة: تحديث',
  'share_url': 'القائمة: مشاركة الرابط',
  'groups': 'القائمة: مجموعاتي',
  'support': 'القائمة: الدعم',
  'reset': 'القائمة: إعادة ضبط',
  'exit': 'القائمة: خروج',
};

bool isHidden(String key) => sp.getBool('cc_$key') ?? false;

/// Null when nothing on the page is switched off.
String? controlScript() {
  final on = _page.keys.where(isHidden).toList();
  if (on.isEmpty) return null;
  return '''
$kWatchScript
(function(){
  if(window.slimControl) return;
  window.slimControl=true;
  var on=${jsonEncode(on)};
  var words={likes:['أعجبني','إعجاب','like'],comments:['تعليق','التعليق','comment'],
    share:['مشاركة','share'],stories:['قصة','القصة','القصص','story','stories','create story'],
    composer:['بم تفكر','بمَ تفكر',"what's on your mind",'create a post']};
  var css='';
  if(on.indexOf('images')>=0) css+='div[data-tracking-duration-id] img,div[role="article"] img{visibility:hidden!important}';
  if(on.indexOf('tabs')>=0) css+='[role="tablist"],[role="tab"]{display:none!important}';
  var s=document.createElement('style'); s.textContent=css; document.head.appendChild(s);
  // A row is found through one thing inside it, then hidden as a whole.
  function row(e,max){
    // Already hidden: climbing again would take the boxes around it.
    if(!e.getClientRects().length) return;
    while(e.parentElement && e.parentElement!==document.body &&
          e.parentElement.getAttribute('data-type')!=='vscroller' &&
          !e.parentElement.matches('[data-tracking-duration-id],[role="article"]') &&
          e.parentElement.offsetHeight<=max) e=e.parentElement;
    e.style.setProperty('display','none','important');
  }
  // The whole post goes, found by the author name at its top.
  function anonymous(){
    document.querySelectorAll('span,div,a,strong,h3,h4').forEach(function(e){
      if(e.children.length) return;
      var post=e.closest('div[data-tracking-duration-id],div[role="article"]');
      if(!post || !e.offsetParent) return;
      var t=e.textContent.replace(/[\\u064B-\\u065F\\u200E\\u200F\\u061C\\u202A-\\u202E\\u2066-\\u2069]/g,'').trim();
      if(t.length>40 || !/^((عضو|عضوة|مشارك|مشاركة|منشور) مجهول|anonymous (member|participant|post))/i.test(t)) return;
      // Lower down it is only text that mentions these words.
      if(e.getBoundingClientRect().top-post.getBoundingClientRect().top>90) return;
      if(post.hasAttribute('data-actual-height')) post.setAttribute('data-actual-height','0');
      post.style.setProperty('display','none','important');
    });
  }
  // A shared post that can no longer be seen: hidden with its author.
  function unavailable(){
    document.querySelectorAll('span,div,strong,h3,h4').forEach(function(e){
      if(e.children.length) return;
      var t=e.textContent.replace(/[\\u064B-\\u065F\\u200E\\u200F\\u061C\\u202A-\\u202E\\u2066-\\u2069]/g,'').trim();
      if(t.length>60 || !/^(هذا المحتوى غير (متوفر|متاح)|this content isn.t available)/i.test(t)) return;
      var post=e.closest('div[data-tracking-duration-id],div[role="article"]');
      if(!post) return;
      if(post.hasAttribute('data-actual-height')) post.setAttribute('data-actual-height','0');
      post.style.setProperty('display','none','important');
    });
  }
  function extra(){
    if(on.indexOf('gone')>=0) unavailable();
    if(on.indexOf('anon')>=0) anonymous();
    document.querySelectorAll('span,div,[aria-label]').forEach(function(e){
      var a=(e.getAttribute('aria-label')||'').trim().toLowerCase();
      var t=e.children.length?'':e.textContent.trim().toLowerCase();
      if(on.indexOf('composer')>=0 && /^(انشر تحديث|بم تفكر|بمَ تفكر|what's on your mind)/.test(t||a)) row(e,160);
      if(on.indexOf('header')>=0){
        var top=e.getBoundingClientRect().top;
        if(e.offsetParent && top<120 && (t==='facebook' || /^(facebook|القائمة|menu|بحث|البحث|search)/.test(a))) row(e,90);
      }
    });
  }
  function run(){
    extra();
    document.querySelectorAll('[aria-label]').forEach(function(e){
      var a=e.getAttribute('aria-label').trim().toLowerCase();
      on.forEach(function(k){
        // The posts screen's mark needs the buttons' line; it hides them.
        if(window.slimPostsMark && (k==='likes'||k==='comments'||k==='share')) return;
        (words[k]||[]).forEach(function(w){
          if(a===w||a.indexOf(w+' ')===0||a.indexOf(w+',')===0||a.indexOf(w+'،')===0)
            e.style.setProperty('display','none','important');
        });
      });
    });
  }
  window.slimWatch(run,300);
  run();
})();
''';
}

class ControlCenterPage extends StatefulWidget {
  const ControlCenterPage({super.key});

  @override
  State<ControlCenterPage> createState() => _ControlCenterPageState();
}

class _ControlCenterPageState extends State<ControlCenterPage> {
  List<Widget> _section(String title, Map<String, String> items) => [
        ListTile(
          title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final e in items.entries)
          SwitchListTile(
            title: Text(e.value),
            value: isHidden(e.key),
            onChanged: (v) async {
              await sp.setBool('cc_${e.key}', v);
              if (mounted) setState(() {});
            },
          ),
      ];

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('مركز التحكم')),
          body: ListView(
            children: [
              const ListTile(
                subtitle: Text('فعّل المفتاح للإخفاء، ثم أعد تشغيل التطبيق.'),
              ),
              ..._section('عناصر فيسبوك', _page),
              ..._section('أزرار التطبيق', _app),
            ],
          ),
        ),
      );
}

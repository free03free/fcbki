import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

const _page = {
  'likes': 'أزرار الإعجاب',
  'comments': 'التعليقات وأزرارها',
  'share': 'أزرار المشاركة',
  'stories': 'القصص',
  'composer': 'مربع كتابة منشور',
  'images': 'صور المنشورات',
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
    while(e.parentElement && e.parentElement!==document.body &&
          e.parentElement.getAttribute('data-type')!=='vscroller' &&
          e.parentElement.offsetHeight<=max) e=e.parentElement;
    e.style.setProperty('display','none','important');
  }
  function extra(){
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
        (words[k]||[]).forEach(function(w){
          if(a===w||a.indexOf(w+' ')===0||a.indexOf(w+',')===0||a.indexOf(w+'،')===0)
            e.style.setProperty('display','none','important');
        });
      });
    });
  }
  var t;
  new MutationObserver(function(){
    if(!t) t=setTimeout(function(){t=0;run();},300);
  }).observe(document.documentElement,{childList:true,subtree:true});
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

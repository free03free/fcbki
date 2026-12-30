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

const _group = {
  'follow': 'أزرار المتابعة والانضمام',
  'invite': 'زر الدعوة',
  'members': 'صور الأعضاء',
  'group_info': 'نوع المجموعة وعدد الأعضاء',
  'group_tabs': 'أقسام المجموعة: الفيديو والإعلامات والمناسبات',
  'post_tools': 'أدوات النشر: صورة وشعور واستطلاع',
  'sort': 'شريط الفرز',
  'post_menu': 'النقاط الثلاث على المنشور',
};

/// What reading mode hides on top of the switches the parent set. It never
/// writes them, so turning it off brings each one back as it was.
const _readerKeys = {
  'likes', 'comments', 'share', 'composer', 'follow', 'invite', 'members',
  'group_info', 'group_tabs', 'post_tools', 'sort', 'post_menu',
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

bool _forced(String key) =>
    (sp.getBool('cc_reader') ?? false) && _readerKeys.contains(key);

bool isHidden(String key) =>
    _forced(key) || (sp.getBool('cc_$key') ?? false);

/// Null when nothing on the page is switched off.
String? controlScript() {
  final on = [..._page.keys, ..._group.keys].where(isHidden).toList();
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
  // Groups and pages word their boxes differently and often without a label,
  // so these are found by the visible text, ignoring Arabic vowel marks.
  function boxes(){
    document.querySelectorAll('span,div,[aria-label]').forEach(function(e){
      // Already hidden: climbing again would swallow the whole post.
      if(!e.offsetParent) return;
      var s=e.getAttribute('aria-label')||(e.children.length?'':e.textContent);
      s=s.replace(/[\\u064B-\\u065F\\u0670\\u200E\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uE000-\\uF8FF]/g,'').trim().toLowerCase();
      if(!s || s.length>40) return;
      if(on.indexOf('comments')>=0 && /^(اكتب تعليقا|اكتب ردا|write a comment|write a public comment|write a reply|comment as )/.test(s)) row(e,110);
      if(on.indexOf('composer')>=0){
        if(/^(اكتب شيئا|write something)/.test(s)) row(e,110);
        if(/^(منشور مجهول الهوية|anonymous post)/.test(s)) row(e,90);
      }
    });
  }
  function clean(s){
    return (s||'').replace(/[\\u064B-\\u065F\\u0670\\u200E\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uE000-\\uF8FF\\uD800-\\uDFFF]/g,'').trim().toLowerCase();
  }
  function hide(e){e.style.setProperty('display','none','important');}
  // One button: climbs only through wrappers that hold nothing else.
  function chip(e){
    var t=clean(e.textContent);
    while(e.parentElement && e.parentElement!==document.body && clean(e.parentElement.textContent)===t &&
          e.parentElement.offsetHeight<=60 && e.parentElement.offsetWidth<innerWidth*0.7) e=e.parentElement;
    hide(e);
  }
  function has(k){return on.indexOf(k)>=0;}
  function group(){
    document.querySelectorAll('span,div,a,button,[aria-label]').forEach(function(e){
      if(!e.offsetParent) return;
      var t=e.children.length?'':clean(e.textContent), a=clean(e.getAttribute('aria-label')), s=t||a;
      if(!s || s.length>40) return;
      if(has('follow') && /^(متابعة|انضمام|انضم|follow|join|join group)$/.test(s)) chip(e);
      if(has('invite') && /^(دعوة|invite)$/.test(s)) chip(e);
      if(has('group_tabs') && /^(مقاطع الفيديو|الاعلامات|الإعلامات|المناسبات|videos|announcements|events)$/.test(t)) chip(e);
      // Visible text only: pictures are often labelled "photo" too.
      if(has('post_tools') && /^(صورة|شعور|استطلاع|photo|feeling|poll)$/.test(t)) chip(e);
      if(has('group_info') && /^(مجموعة (خاصة|عامة)|private group|public group)/.test(t)) row(e,40);
      if(has('sort') && /^(الاكثر ملاءمة|الأكثر ملاءمة|most relevant)$/.test(t)) row(e,60);
      if(has('post_menu') && /^(المزيد من الخيارات|خيارات المنشور|المزيد|more|more options|post menu)$/.test(a) && e.offsetWidth<80) hide(e);
    });
    if(!has('members')) return;
    // A strip of several small round pictures is the member row.
    document.querySelectorAll('img').forEach(function(i){
      if(!i.offsetParent || i.offsetWidth<20 || i.offsetWidth>45) return;
      var n=i.parentElement;
      for(var j=0;j<3 && n && n.offsetHeight<=60;j++,n=n.parentElement){
        var small=Array.from(n.querySelectorAll('img')).filter(function(x){return x.offsetWidth>=20 && x.offsetWidth<=45;});
        if(small.length>=4){hide(n);return;}
      }
    });
  }
  function run(){
    extra();
    group();
    boxes();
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
    if(!t) t=setTimeout(function(){t=0;run();},50);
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
  Widget get _reader => SwitchListTile(
        title: const Text('وضع القراءة فقط'),
        subtitle: const Text('يخفي أزرار التفاعل والنشر وعناصر المجموعات'),
        value: sp.getBool('cc_reader') ?? false,
        onChanged: (v) async {
          await sp.setBool('cc_reader', v);
          if (mounted) setState(() {});
        },
      );

  List<Widget> _section(String title, Map<String, String> items) => [
        ListTile(
          title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final e in items.entries)
          SwitchListTile(
            title: Text(e.value),
            subtitle:
                _forced(e.key) ? const Text('مفعّل بوضع القراءة') : null,
            value: isHidden(e.key),
            onChanged: _forced(e.key)
                ? null
                : (v) async {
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
              _reader,
              ..._section('عناصر فيسبوك', _page),
              ..._section('المجموعات والصفحات', _group),
              ..._section('أزرار التطبيق', _app),
            ],
          ),
        ),
      );
}

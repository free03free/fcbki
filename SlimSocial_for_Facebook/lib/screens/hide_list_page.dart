import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

const kHideListKey = 'hide_list';

/// `{"t": name, "all": hide the whole post or section}`.
List<Map<String, dynamic>> hideList() =>
    (jsonDecode(sp.getString(kHideListKey) ?? '[]') as List)
        .cast<Map<String, dynamic>>();

/// Null when the list is empty.
String? hideListScript() {
  final items = hideList();
  if (items.isEmpty) return null;
  return '''
(function(){
  if(window.slimHideList) return;
  window.slimHideList=true;
  var L=${jsonEncode(items)};
  function clean(s){
    return (s||'').replace(/[\\u064B-\\u065F\\u0670\\u0640\\u200E\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uE000-\\uF8FF]/g,'')
      .replace(/[\\uDB80-\\uDBFF][\\uDC00-\\uDFFF]/g,'').trim().toLowerCase();
  }
  L.forEach(function(i){i.t=clean(i.t);});
  function off(n){
    if(n.hasAttribute('data-actual-height')) n.setAttribute('data-actual-height','0');
    n.style.setProperty('display','none','important');
  }
  function block(e){
    var post=e.closest('div[data-tracking-duration-id],div[role="article"]');
    if(post) return post;
    var n=e,max=window.innerHeight*1.2;
    while(n.parentElement && n.parentElement!==document.body &&
          n.parentElement.getAttribute('data-type')!=='vscroller' &&
          n.parentElement.offsetHeight<=max) n=n.parentElement;
    return n;
  }
  function run(){
    document.querySelectorAll('span,div,a,button,[aria-label]').forEach(function(e){
      var a=clean(e.getAttribute('aria-label'));
      var t=e.children.length?'':clean(e.textContent);
      if(!a && !t) return;
      L.forEach(function(i){
        if(a!==i.t && t!==i.t) return;
        off(i.all?block(e):(e.closest('button,a,[role="button"],[role="menuitem"],[role="tab"]')||e));
      });
    });
  }
  var timer;
  new MutationObserver(function(){
    if(!timer) timer=setTimeout(function(){timer=0;run();},300);
  }).observe(document.documentElement,{childList:true,subtree:true});
  run();
})();
''';
}

class HideListPage extends StatefulWidget {
  const HideListPage({super.key});

  @override
  State<HideListPage> createState() => _HideListPageState();
}

class _HideListPageState extends State<HideListPage> {
  final _items = hideList();
  final _name = TextEditingController();
  bool _all = false;

  Future<void> _save() async {
    await sp.setString(kHideListKey, jsonEncode(_items));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('قائمة الإخفاء')),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'الاسم كما يظهر على الشاشة',
                ),
              ),
              SwitchListTile(
                value: _all,
                onChanged: (v) => setState(() => _all = v),
                title: const Text('إخفاء المنشور أو القسم كاملاً'),
              ),
              FilledButton(
                onPressed: () {
                  final t = _name.text.trim();
                  if (t.length < 2) return;
                  _items.add({'t': t, 'all': _all});
                  _name.clear();
                  _save();
                },
                child: const Text('إضافة'),
              ),
              const Text('تسري التغييرات بعد تحديث الصفحة.'),
              for (var i = 0; i < _items.length; i++)
                ListTile(
                  title: Text(_items[i]['t'] as String),
                  subtitle: Text(
                    _items[i]['all'] == true ? 'القسم كاملاً' : 'العنصر فقط',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      _items.removeAt(i);
                      _save();
                    },
                  ),
                ),
            ],
          ),
        ),
      );
}

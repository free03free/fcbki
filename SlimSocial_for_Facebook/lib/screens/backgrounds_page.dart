import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';

const _choices = <String, Color?>{
  'الأصلية': null,
  'رمادي': Color(0xFFE0E0E0),
  'رمادي دافئ': Color(0xFFE6E2DC),
  'بيج': Color(0xFFF5ECD7),
  'أخضر هادئ': Color(0xFFDCEBDD),
  'أزرق هادئ': Color(0xFFDCE8F2),
};

const _screens = {
  'bg_app': 'خلفية التطبيق (كل شاشاته والرئيسية)',
  'bg_groups': 'خلفية مجموعاتي',
  'bg_group': 'خلفية داخل المجموعة',
  'bg_page': 'خلفية صفحة فيسبوك',
};

/// The colour chosen for [key], or null for the original one. The dark theme
/// keeps its own colours: its light text would vanish on these.
/// The stored choice for [key]. "My groups" starts as warm grey.
String? _choice(String key) =>
    sp.getString(key) ?? (key == 'bg_groups' ? 'رمادي دافئ' : null);

Color? background(String key) => CustomCss.darkThemeCss.isEnabled()
    ? null
    : _choices[_choice(key)];

String? _hex(String key) {
  final color = background(key);
  if (color == null) return null;
  return '#${(color.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
}

/// Repaints Facebook's white surfaces with the colour of the kind of page
/// being shown. Null when every web page keeps its original background.
String? backgroundScript() {
  final colors = {
    'feed': _hex('bg_app'),
    'group': _hex('bg_group'),
    'page': _hex('bg_page'),
  };
  if (colors.values.every((c) => c == null)) return null;
  return '''
(function(colors){
  if(window.slimBg || !document.body) return;
  window.slimBg=true;
  var root=document.documentElement;
  // Facebook moves between pages without loading, so the address is re-read.
  var inside=false, path=null, late=[], timer=null;
  function pick(){
    var p=location.pathname;
    if(p===path) return false;
    path=p;
    var kind=/^\\/(home\\.php)?\$/.test(p)?'feed':/^\\/groups\\//.test(p)?'group':'page';
    inside=kind!=='feed' && !!colors[kind];
    root.style.setProperty('--slim-bg',colors[kind]||'#ffffff');
    return true;
  }
  function paint(el){
    if(el.style.getPropertyValue('background-color').indexOf('--slim-bg')>=0) return;
    var m=getComputedStyle(el).backgroundColor.match(/[\\d.]+/g);
    if(!m || (m.length>3 && +m[3]<0.9)) return;
    // Groups and pages also use off-white surfaces. Elsewhere pure white
    // only. Darker grey lines between posts stay visible.
    var low=Math.min(+m[0],+m[1],+m[2]), high=Math.max(+m[0],+m[1],+m[2]);
    if(low>=250 || (inside && low>=238 && high-low<=10)){
      el.style.setProperty('background-color','var(--slim-bg)','important');
    }
  }
  function all(n){
    if(n.nodeType!==1) return;
    paint(n);
    n.querySelectorAll('*').forEach(paint);
  }
  // The whole page is read only on opening and after moving to another one.
  function sweep(){
    paint(root);
    all(document.body);
    [1000,3000].forEach(function(t){setTimeout(function(){all(document.body);},t);});
  }
  pick();
  sweep();
  // Afterwards only what is new gets read: once now, and once more a second
  // later in case its style arrives late.
  new MutationObserver(function(list){
    if(pick()) sweep();
    list.forEach(function(c){
      if(c.type==='attributes'){ paint(c.target); return; }
      c.addedNodes.forEach(function(n){all(n); late.push(n);});
    });
    if(!timer && late.length) timer=setTimeout(function(){
      timer=null;
      late.splice(0).forEach(function(n){if(n.isConnected) all(n);});
    },1000);
  }).observe(document.body,
    {childList:true,subtree:true,attributes:true,attributeFilter:['class','style']});
})(${jsonEncode(colors)});
''';
}

class BackgroundsPage extends StatefulWidget {
  const BackgroundsPage({super.key});

  @override
  State<BackgroundsPage> createState() => _BackgroundsPageState();
}

class _BackgroundsPageState extends State<BackgroundsPage> {
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('الخلفيات')),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              const Text(
                'تظهر داخل صفحات فيسبوك بعد تحديث الصفحة. '
                'لا تعمل مع الوضع الليلي.',
              ),
              for (final screen in _screens.entries) ...[
                const Divider(),
                Text(
                  screen.value,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final choice in _choices.entries)
                      ChoiceChip(
                        avatar: CircleAvatar(
                          backgroundColor: choice.value ?? Colors.white,
                        ),
                        label: Text(choice.key),
                        selected: (_choice(screen.key) ?? 'الأصلية') ==
                            choice.key,
                        onSelected: (_) async {
                          await sp.setString(screen.key, choice.key);
                          if (!context.mounted) return;
                          // Rebuilds the app, so every screen takes it.
                          SlimSocialApp.of(context).changeTheme(
                            CustomCss.darkThemeCss.isEnabled()
                                ? ThemeMode.dark
                                : ThemeMode.light,
                          );
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

const _key = 'blocked_words';

List<String> blockedWords() => sp.getStringList(_key) ?? [];

/// Ignores case, Arabic diacritics and the common spellings of a letter.
String _clean(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640\u200E\u200F]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي');

const _exactKey = 'blocked_words_exact';

bool _exact() => sp.getBool(_exactKey) ?? false;

/// One pattern for Dart and the page. Exact means no letter or digit on
/// either side of the word.
String _pattern() {
  final any = blockedWords().map((w) => RegExp.escape(_clean(w))).join('|');
  if (!_exact()) return any;
  return '(?:^|[^\\p{L}\\p{N}])(?:$any)(?![\\p{L}\\p{N}])';
}

bool hasBlockedWord(String text) =>
    blockedWords().isNotEmpty &&
    RegExp(_pattern(), unicode: true).hasMatch(_clean(text));

/// On the feed a matching post is hidden (going home would loop). Any other
/// page showing a word is left for [home] at once. Null when there are no words.
String? blockedWordsScript(String home) {
  if (blockedWords().isEmpty) return null;
  return '''
(function(){
  if(window.slimWords) return;
  window.slimWords=true;
  var re=new RegExp(${jsonEncode(_pattern())},'u'), home=${jsonEncode(home)};
  function clean(s){
    return (s||'').toLowerCase().replace(/[\\u064B-\\u065F\\u0670\\u0640\\u200E\\u200F]/g,'')
      .replace(/[أإآ]/g,'ا').replace(/ة/g,'ه').replace(/ى/g,'ي');
  }
  function hit(s){return re.test(clean(s));}
  // Keeps words from neighbouring elements apart.
  function textOf(p){
    var walk=document.createTreeWalker(p,NodeFilter.SHOW_TEXT), out=[];
    while(walk.nextNode()) out.push(walk.currentNode.nodeValue);
    return out.join(' ');
  }
  var leaving=false;
  function run(){
    if(!document.body) return;
    // Lists of posts: the feed, a group and a Facebook page.
    if(/^\\/(home\\.php|profile\\.php|groups\\/[^\\/]+\\/?|(p|people|pages)\\/[^\\/]+(\\/\\d+)?\\/?|(?!(photo|story|permalink|search|watch|reels?|stories)(\\.php)?(\\/|\$))[^\\/]+\\/?)?\$/.test(location.pathname)){
      leaving=false;
      document.querySelectorAll('div[data-tracking-duration-id],div[role="article"]').forEach(function(p){
        var bad=hit(textOf(p));
        if(bad) p.style.setProperty('display','none','important');
        else if(p.hasAttribute('data-slim-word')) p.style.removeProperty('display');
        if(bad) p.setAttribute('data-slim-word','1'); else p.removeAttribute('data-slim-word');
      });
    } else if(!leaving && !/login|checkpoint/.test(location.pathname) && hit(document.body.innerText)){
      leaving=true;
      document.documentElement.style.visibility='hidden';
      location.replace(home);
    }
  }
  var timer;
  new MutationObserver(function(){
    if(!timer) timer=setTimeout(function(){timer=0;run();},100);
  }).observe(document.documentElement,{childList:true,subtree:true,characterData:true});
  setInterval(run,1000);
  run();
})();
''';
}

class BlockedWordsPage extends StatefulWidget {
  const BlockedWordsPage({super.key});

  @override
  State<BlockedWordsPage> createState() => _BlockedWordsPageState();
}

class _BlockedWordsPageState extends State<BlockedWordsPage> {
  final _words = blockedWords();
  final _input = TextEditingController();

  Future<void> _save() async {
    await sp.setStringList(_key, _words);
    if (mounted) setState(() {});
  }

  void _add() {
    final word = _input.text.trim();
    if (word.length < 2 || _words.contains(word)) return;
    _words.add(word);
    _input.clear();
    _save();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('الكلمات المحظورة')),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              TextField(
                controller: _input,
                onSubmitted: (_) => _add(),
                decoration: const InputDecoration(labelText: 'كلمة أو عبارة'),
              ),
              FilledButton(onPressed: _add, child: const Text('إضافة')),
              SwitchListTile(
                value: _exact(),
                onChanged: (v) async {
                  await sp.setBool(_exactKey, v);
                  if (mounted) setState(() {});
                },
                title: const Text('تطابق تام'),
                subtitle: Text(
                  _exact()
                      ? 'الكلمة وحدها فقط: «حب» لا تحجب «حبوب»'
                      : 'تطابق جزئي: «حب» تحجب «حبوب» أيضًا',
                ),
              ),
              const Text('تسري التغييرات بعد تحديث الصفحة.'),
              for (var i = 0; i < _words.length; i++)
                ListTile(
                  title: Text(_words[i]),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      _words.removeAt(i);
                      _save();
                    },
                  ),
                ),
            ],
          ),
        ),
      );
}

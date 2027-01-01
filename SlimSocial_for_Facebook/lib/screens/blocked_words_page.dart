import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';

const _key = 'blocked_words';

/// Splitting here too repairs lists saved before commas were understood.
List<String> blockedWords() =>
    mergeBlockedEntries([], sp.getStringList(_key) ?? []);

/// Latin, Arabic and CJK commas and semicolons, and new lines. A space does
/// not split, so a sentence stays one entry.
final _separators = RegExp(r'[,،;؛，、；\n\r]+');

List<String> splitBlockedInput(String input) => input
    .split(_separators)
    .map((w) => w.replaceAll(RegExp(r'\s+'), ' ').trim())
    .where((w) => w.isNotEmpty)
    .toList();

/// One letter would hide nearly everything, except in Chinese or Japanese
/// where a single character is a whole word.
bool _longEnough(String word) {
  final clean = _clean(word);
  return clean.length >= 2 ||
      RegExp(r'[\u3040-\u30FF\u3400-\u9FFF\uAC00-\uD7AF]').hasMatch(clean);
}

/// [current] plus every usable entry of [added], without repeats.
List<String> mergeBlockedEntries(List<String> current, List<String> added) {
  final result = [...current];
  final seen = result.map(_clean).toSet();
  for (final word in added.expand(splitBlockedInput)) {
    if (_longEnough(word) && seen.add(_clean(word))) result.add(word);
  }
  return result;
}

bool isBlockedSentence(String entry) => entry.contains(' ');

/// Ignores case, Arabic diacritics and the common spellings of a letter.
String _clean(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640\u200E\u200F]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي');

const _exactKey = 'blocked_words_exact';

bool _exact() => sp.getBool(_exactKey) ?? false;

/// One pattern for Dart and the page. Exact means no letter, mark or digit on
/// either side of the word.
String _pattern() => blockedPattern(blockedWords(), exact: _exact());

String blockedPattern(List<String> words, {required bool exact}) {
  //a sentence still matches across line breaks and repeated spaces
  final any = words
      .map((w) => RegExp.escape(_clean(w)).replaceAll(' ', r'\s+'))
      .join('|');
  if (!exact) return any;
  return '(?:^|[^\\p{L}\\p{M}\\p{N}])(?:$any)(?![\\p{L}\\p{M}\\p{N}])';
}

bool hasBlockedWord(String text) =>
    blockedWords().isNotEmpty &&
    RegExp(_pattern(), unicode: true).hasMatch(_clean(text));

/// On the feed a matching post is hidden (going home would loop). Any other
/// page showing a word is left for [home] at once. Null when there are no words.
String? blockedWordsScript(String home) {
  if (blockedWords().isEmpty) return null;
  return '''
$kWatchScript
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
  setInterval(window.slimWatch(run,250,{childList:true,subtree:true,characterData:true}),3000);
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
  var _words = blockedWords();
  final _input = TextEditingController();
  var _query = '';

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _save(List<String> words) async {
    setState(() => _words = words);
    await sp.setStringList(_key, words);
  }

  void _notify(String text, {VoidCallback? undo}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text, textDirection: TextDirection.rtl),
          //with an action a snack bar otherwise stays until dismissed
          persist: false,
          action: undo == null
              ? null
              : SnackBarAction(label: 'تراجع', onPressed: undo),
        ),
      );
  }

  void _add() {
    final typed = splitBlockedInput(_input.text);
    if (typed.isEmpty) return;
    final merged = mergeBlockedEntries(_words, typed);
    final added = merged.length - _words.length;
    final skipped = typed.length - added;
    _input.clear();
    _save(merged);
    _notify(
      'أُضيف: $added${skipped > 0 ? ' · تُجوهل (مكرر أو حرف واحد): $skipped' : ''}',
    );
  }

  void _remove(List<String> entries, String message) {
    final before = _words;
    _save(before.where((w) => !entries.contains(w)).toList());
    _notify(
      message,
      undo: () {
        if (mounted) _save(before);
      },
    );
  }

  Future<void> _edit(String entry) async {
    final text = await showDialog<String>(
      context: context,
      builder: (context) => _EditDialog(entry),
    );
    if (text == null || !mounted) return;
    final index = _words.indexOf(entry);
    if (index < 0) return;
    final rest = [..._words]..removeAt(index);
    final merged = mergeBlockedEntries(rest, [text]);
    if (merged.length == rest.length) {
      _notify('لم يُحفظ التعديل: النص مكرر أو حرف واحد');
      return;
    }
    //the edited entry keeps its place
    final fresh = merged.sublist(rest.length);
    _save(rest..insertAll(index, fresh));
  }

  Future<void> _confirmClear(String title, List<String> entries) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('حذف كل $title؟'),
          content: Text('العدد: ${entries.length}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (yes == true && mounted) _remove(entries, 'حُذفت $title');
  }

  /// Shows, while typing, how the text is going to be split.
  Widget _preview() {
    final typed = splitBlockedInput(_input.text);
    if (typed.isEmpty) return const SizedBox.shrink();
    final sentences = typed.where(isBlockedSentence).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('كلمات: ${typed.length - sentences} · جمل: $sentences'),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<String> entries,
    required Widget child,
  }) =>
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$title (${entries.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'حذف الكل',
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: () => _confirmClear(title, entries),
                  ),
                ],
              ),
              child,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final query = _clean(_query.trim());
    final shown = _words.where((w) => _clean(w).contains(query)).toList()
      ..sort((a, b) => _clean(a).compareTo(_clean(b)));
    final words = shown.where((w) => !isBlockedSentence(w)).toList();
    final sentences = shown.where(isBlockedSentence).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الكلمات المحظورة')),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: _input,
              minLines: 1,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'كلمات أو جمل',
                helperText: 'افصل بينها بفاصلة ، أو , أو بسطر جديد',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            _preview(),
            FilledButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('إضافة'),
            ),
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
            if (_words.length > 5)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    labelText: 'بحث في القائمة',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
            if (words.isNotEmpty)
              _section(
                title: 'الكلمات',
                icon: Icons.label_outline,
                entries: words,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final w in words)
                      InputChip(
                        key: ValueKey(w),
                        label: Text(w, textDirection: directionOf(w)),
                        tooltip: 'اضغط للتعديل',
                        onPressed: () => _edit(w),
                        onDeleted: () => _remove([w], 'حُذف «$w»'),
                        deleteButtonTooltipMessage: 'حذف',
                      ),
                  ],
                ),
              ),
            if (sentences.isNotEmpty)
              _section(
                title: 'الجمل',
                icon: Icons.notes,
                entries: sentences,
                child: Column(
                  children: [
                    for (final w in sentences)
                      ListTile(
                        key: ValueKey(w),
                        contentPadding: EdgeInsets.zero,
                        title: Text(w, textDirection: directionOf(w)),
                        onTap: () => _edit(w),
                        trailing: IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove([w], 'حُذفت الجملة'),
                        ),
                      ),
                  ],
                ),
              ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _words.isEmpty ? 'لا توجد كلمات محظورة بعد' : 'لا توجد نتائج',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Right to left when the first Arabic or Hebrew letter comes before any other.
TextDirection directionOf(String text) {
  final first = RegExp(r'\p{L}', unicode: true).firstMatch(text)?.group(0);
  return first != null && RegExp(r'[\u0590-\u08FF\uFB1D-\uFEFC]').hasMatch(first)
      ? TextDirection.rtl
      : TextDirection.ltr;
}

/// Owns its text controller, so it lives as long as the closing animation.
class _EditDialog extends StatefulWidget {
  const _EditDialog(this.entry);

  final String entry;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _text = TextEditingController(text: widget.entry);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تعديل'),
          content: TextField(
            controller: _text,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, _text.text),
              child: const Text('حفظ'),
            ),
          ],
        ),
      );
}

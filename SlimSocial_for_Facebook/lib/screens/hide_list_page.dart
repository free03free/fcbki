import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/blocked_words_page.dart';
import 'package:slimsocial_for_facebook/utils/watch.dart';

const kHideListKey = 'hide_list';

/// `{"t": name, "all": hide the whole post or section}`.
List<Map<String, dynamic>> hideList() =>
    (jsonDecode(sp.getString(kHideListKey) ?? '[]') as List)
        .cast<Map<String, dynamic>>();

/// [items] with [name] stored once: a name already there takes the new type.
/// One-letter names are ignored.
List<Map<String, dynamic>> putHideItem(
  List<Map<String, dynamic>> items,
  String name, {
  required bool all,
}) {
  if (name.length < 2) return items;
  final key = name.toLowerCase();
  return [
    ...items.where((i) => (i['t'] as String).toLowerCase() != key),
    {'t': name, 'all': all},
  ];
}

/// Null when the list is empty.
String? hideListScript() {
  final items = hideList();
  if (items.isEmpty) return null;
  return '''
$kWatchScript
(function(){
  if(window.slimHideList) return;
  window.slimHideList=true;
  var L=${jsonEncode(items)};
  function clean(s){
    return (s||'').replace(/[\\u064B-\\u065F\\u0670\\u0640\\u200E\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uE000-\\uF8FF]/g,'')
      .replace(/[\\uDB80-\\uDBFF][\\uDC00-\\uDFFF]/g,'').replace(/\\s+/g,' ').trim().toLowerCase();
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
  window.slimWatch(run,300);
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
  var _items = hideList();
  final _input = TextEditingController();
  var _all = false;
  var _query = '';

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _save(List<Map<String, dynamic>> items) async {
    setState(() => _items = items);
    await sp.setString(kHideListKey, jsonEncode(items));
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
    final names = splitBlockedInput(_input.text);
    if (names.isEmpty) return;
    var items = _items;
    for (final name in names) {
      items = putHideItem(items, name, all: _all);
    }
    final skipped = names.where((n) => n.length < 2).length;
    _input.clear();
    _save(items);
    _notify(
      skipped > 0 ? 'تُجوهل $skipped (حرف واحد)' : 'حُفظت القائمة',
    );
  }

  void _remove(List<Map<String, dynamic>> entries, String message) {
    final before = _items;
    _save(before.where((i) => !entries.contains(i)).toList());
    _notify(
      message,
      undo: () {
        if (mounted) _save(before);
      },
    );
  }

  Future<void> _edit(Map<String, dynamic> item) async {
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (context) => _EditDialog(
        item['t'] as String,
        all: item['all'] == true,
      ),
    );
    if (result == null || !mounted) return;
    final names = splitBlockedInput(result.$1)
        .where((n) => n.length >= 2)
        .toList();
    if (names.isEmpty) {
      _notify('لم يُحفظ التعديل: الاسم أقصر من حرفين');
      return;
    }
    var items = _items.where((i) => i != item).toList();
    for (final name in names) {
      items = putHideItem(items, name, all: result.$2);
    }
    await _save(items);
  }

  /// Switches between hiding the item only and hiding the whole section.
  void _move(Map<String, dynamic> item) {
    final all = item['all'] != true;
    _save(putHideItem(_items, item['t'] as String, all: all));
    _notify(all ? 'نُقل إلى «القسم كاملاً»' : 'نُقل إلى «العنصر فقط»');
  }

  Future<void> _confirmClear(
    String title,
    List<Map<String, dynamic>> entries,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('حذف كل «$title»؟'),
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
    if (yes == true && mounted) _remove(entries, 'حُذف قسم «$title»');
  }

  Widget _section(
    String title,
    IconData icon,
    List<Map<String, dynamic>> entries,
  ) =>
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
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
              for (final item in entries)
                ListTile(
                  key: ValueKey(item['t']),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    item['t'] as String,
                    textDirection: directionOf(item['t'] as String),
                  ),
                  onTap: () => _edit(item),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'نقل إلى القسم الآخر',
                        icon: const Icon(Icons.swap_vert),
                        onPressed: () => _move(item),
                      ),
                      IconButton(
                        tooltip: 'حذف',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _remove([item], 'حُذف الاسم'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    String name(Map<String, dynamic> i) => (i['t'] as String).toLowerCase();
    final query = _query.trim().toLowerCase();
    final shown = _items.where((i) => name(i).contains(query)).toList()
      ..sort((a, b) => name(a).compareTo(name(b)));
    final only = shown.where((i) => i['all'] != true).toList();
    final whole = shown.where((i) => i['all'] == true).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('قائمة الإخفاء')),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: _input,
              minLines: 1,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'الأسماء كما تظهر على الشاشة',
                helperText: 'افصل بينها بفاصلة ، أو , أو بسطر جديد',
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              value: _all,
              onChanged: (v) => setState(() => _all = v),
              title: const Text('إخفاء المنشور أو القسم كاملاً'),
            ),
            FilledButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('إضافة'),
            ),
            const Text('تسري التغييرات بعد تحديث الصفحة.'),
            if (_items.length > 5)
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
            if (only.isNotEmpty)
              _section('العنصر فقط', Icons.smart_button_outlined, only),
            if (whole.isNotEmpty)
              _section('القسم كاملاً', Icons.view_agenda_outlined, whole),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _items.isEmpty ? 'القائمة فارغة' : 'لا توجد نتائج',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Owns its text controller, so it lives as long as the closing animation.
/// Pops `(text, hide the whole section)`.
class _EditDialog extends StatefulWidget {
  const _EditDialog(this.name, {required this.all});

  final String name;
  final bool all;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _text = TextEditingController(text: widget.name);
  late var _all = widget.all;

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
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _text,
                autofocus: true,
                minLines: 1,
                maxLines: 4,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _all,
                onChanged: (v) => setState(() => _all = v),
                title: const Text('القسم كاملاً'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, (_text.text, _all)),
              child: const Text('حفظ'),
            ),
          ],
        ),
      );
}

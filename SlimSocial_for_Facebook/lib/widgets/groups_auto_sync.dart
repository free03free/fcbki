import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/import_groups_page.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The setting: add every joined group and liked page to "my groups".
const kGroupsAutoSyncKey = 'groups_auto_sync';

/// The setting: also read every time the app is opened, whatever the timing.
const kGroupsSyncOnOpenKey = 'groups_sync_on_open';

/// When the account was last read to the end, and last tried, in milliseconds.
const kGroupsSyncDoneKey = 'groups_sync_done';
const _kTriedKey = 'groups_sync_tried';

/// Every address this has handled, so one the reader deleted stays deleted.
const kGroupsSyncSeenKey = 'groups_sync_seen';

/// Those that were absent from the last full read of their list.
const _kMissingKey = 'groups_sync_missing';

/// Minutes between two reads; used unless a time of day is chosen.
const kGroupsSyncIntervalKey = 'groups_sync_interval';

/// Minutes after midnight of the daily read; absent when reading by interval.
const kGroupsSyncAtKey = 'groups_sync_at';

/// Weekdays of the timed read, [DateTime.monday] to [DateTime.sunday];
/// absent means every day.
const kGroupsSyncDaysKey = 'groups_sync_days';

const _kDayNames = {
  DateTime.saturday: 'السبت',
  DateTime.sunday: 'الأحد',
  DateTime.monday: 'الاثنين',
  DateTime.tuesday: 'الثلاثاء',
  DateTime.wednesday: 'الأربعاء',
  DateTime.thursday: 'الخميس',
  DateTime.friday: 'الجمعة',
};

Set<int> _savedDays() => {
      for (final d in sp.getStringList(kGroupsSyncDaysKey) ?? <String>[])
        int.parse(d),
    };

/// A quarter, a half, then every hour up to a day.
final kGroupsSyncIntervals = [15, 30, for (var h = 1; h <= 24; h++) h * 60];

/// Whether to read now. A read that was missed, because the app was closed or
/// offline, stays due until it happens. [at] is the chosen minute of the day,
/// or null to go by [interval] minutes, and [days] the weekdays it applies to
/// (none given means all). [waiting] means something awaits its
/// second read before removal, which takes an hour at most.
bool groupsSyncDue(
  DateTime now, {
  required int done,
  required int tried,
  int interval = 24 * 60,
  int? at,
  Set<int> days = const {},
  bool waiting = false,
}) {
  const hour = 60;
  final time = now.millisecondsSinceEpoch;
  final every = at == null && interval < hour ? interval : hour;
  bool passed(int since, int minutes) =>
      time - since >= Duration(minutes: minutes).inMilliseconds;
  //after a read that found nothing, not again straight away
  if (!passed(tried, every)) return false;
  if (done == 0 || (waiting && passed(done, every))) return true;
  if (at == null) return passed(done, interval);
  //the latest chosen moment that has passed, a week back at most
  for (var back = 0; back <= 7; back++) {
    final moment =
        DateTime(now.year, now.month, now.day - back, at ~/ 60, at % 60);
    if (moment.isAfter(now)) continue;
    if (days.isNotEmpty && !days.contains(moment.weekday)) continue;
    return done < moment.millisecondsSinceEpoch;
  }
  return false;
}

String _intervalLabel(int minutes) {
  if (minutes < 60) return 'كل $minutes دقيقة';
  final hours = minutes ~/ 60;
  if (hours == 1) return 'كل ساعة';
  if (hours == 2) return 'كل ساعتين';
  return hours <= 10 ? 'كل $hours ساعات' : 'كل $hours ساعة';
}

String _timeLabel(int minutes) =>
    '${'${minutes ~/ 60}'.padLeft(2, '0')}:${'${minutes % 60}'.padLeft(2, '0')}';

/// The chosen timing, as shown in settings.
String groupsSyncTimingLabel() {
  final at = sp.getInt(kGroupsSyncAtKey);
  if (at == null) {
    return _intervalLabel(sp.getInt(kGroupsSyncIntervalKey) ?? 24 * 60);
  }
  final days = _savedDays();
  final when = days.isEmpty
      ? 'يوميًا'
      : _kDayNames.entries
          .where((d) => days.contains(d.key))
          .map((d) => d.value)
          .join('، ');
  return '$when على الساعة ${_timeLabel(at)}';
}

/// Lets the reader pick an interval or a time of day.
Future<void> chooseGroupsSyncTiming(BuildContext context) async {
  //-1 stands for "at a time of day"
  final current = sp.getInt(kGroupsSyncAtKey) != null
      ? -1
      : sp.getInt(kGroupsSyncIntervalKey) ?? 24 * 60;
  final chosen = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final value in [-1, ...kGroupsSyncIntervals])
                RadioListTile<int>(
                  title: Text(
                    value < 0
                        ? 'في أيام ووقت محدد…'
                        : _intervalLabel(value),
                  ),
                  value: value,
                  groupValue: current,
                  //also when it is chosen already, to change the time
                  toggleable: true,
                  onChanged: (v) => Navigator.pop(context, v ?? value),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (chosen == null) return;
  if (chosen >= 0) {
    await sp.remove(kGroupsSyncAtKey);
    await sp.setInt(kGroupsSyncIntervalKey, chosen);
    return;
  }
  if (!context.mounted) return;
  final days = await showDialog<Set<int>>(
    context: context,
    builder: (context) => _DaysDialog(_savedDays()),
  );
  if (days == null || !context.mounted) return;
  final old = sp.getInt(kGroupsSyncAtKey) ?? 8 * 60;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: old ~/ 60, minute: old % 60),
  );
  if (time == null) return;
  await sp.setInt(kGroupsSyncAtKey, time.hour * 60 + time.minute);
  if (days.length == _kDayNames.length) {
    await sp.remove(kGroupsSyncDaysKey);
  } else {
    await sp.setStringList(kGroupsSyncDaysKey, [for (final d in days) '$d']);
  }
}

/// Pops the chosen weekdays; all of them are ticked when none were saved.
class _DaysDialog extends StatefulWidget {
  const _DaysDialog(this.saved);

  final Set<int> saved;

  @override
  State<_DaysDialog> createState() => _DaysDialogState();
}

class _DaysDialogState extends State<_DaysDialog> {
  late final _days = {
    ...widget.saved.isEmpty ? _kDayNames.keys : widget.saved,
  };

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('أيام البحث'),
          content: Wrap(
            spacing: 8,
            children: [
              for (final d in _kDayNames.entries)
                FilterChip(
                  label: Text(d.value),
                  selected: _days.contains(d.key),
                  onSelected: (on) => setState(
                    () => on ? _days.add(d.key) : _days.remove(d.key),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: _days.isEmpty
                  ? null
                  : () => Navigator.pop(context, _days),
              child: const Text('التالي'),
            ),
          ],
        ),
      );
}

/// One spelling per place, whichever Facebook host or slash it was saved with.
String groupsSyncKey(String url) => url
    .replaceFirst(RegExp(r'^https?://((www|m|web)\.)?'), '')
    .replaceAll(RegExp(r'/+$'), '');

/// The addresses in [found] that are neither saved nor handled before.
List<String> newSyncedPlaces(
  Iterable<String> found, {
  required Iterable<String> saved,
  required Iterable<String> seen,
}) {
  final known = {...saved.map(groupsSyncKey), ...seen};
  return [
    for (final url in found)
      if (known.add(groupsSyncKey(url))) url,
  ];
}

/// What one full read of a list ([groups], or else pages) says was left. A
/// place goes only when two reads in a row miss it, as a slow connection can
/// cut a list short. Only places in [seen] are judged, so a link the reader
/// added that was never in the account's lists stays. All are sync keys.
({Set<String> remove, Set<String> missing}) syncRemovals({
  required Set<String> present,
  required Iterable<String> seen,
  required Set<String> missing,
  required bool groups,
}) {
  bool sameKind(String key) => key.startsWith('facebook.com/groups/') == groups;
  final gone = {
    for (final key in seen)
      if (sameKind(key) && !present.contains(key)) key,
  };
  final remove = gone.intersection(missing);
  return (
    remove: remove,
    missing: {
      ...missing.where((key) => !sameKind(key)),
      ...gone.difference(remove),
    },
  );
}

/// Lies under the whole app and, when a read is due, loads the account's lists
/// in a web view the reader does not see, adding new places and removing left
/// ones. Runs only while the app is on screen: nothing works once it is closed,
/// and a missed read starts shortly after it is opened again.
class GroupsAutoSync extends StatefulWidget {
  const GroupsAutoSync({required this.child, super.key});

  final Widget child;

  /// For the "update now" button.
  static final host = GlobalKey<GroupsAutoSyncState>();

  /// True while the lists are being read.
  static final running = ValueNotifier<bool>(false);

  /// Goes up whenever the saved list changed.
  static final changes = ValueNotifier<int>(0);

  @override
  State<GroupsAutoSync> createState() => GroupsAutoSyncState();
}

class GroupsAutoSyncState extends State<GroupsAutoSync>
    with WidgetsBindingObserver {
  static const _lists = [
    'https://www.facebook.com/groups/joins/',
    'https://www.facebook.com/pages/?category=liked',
  ];

  WebViewController? _web;
  Timer? _timer;

  /// Looks once a minute whether a read is due; that alone uses no network.
  Timer? _clock;
  var _checking = false;
  var _manual = false;

  /// A read owed to this opening of the app, kept until one ends.
  var _onOpen = true;
  var _left = false;

  /// Address to name and picture address, for the list being read.
  final _found = <String, Map<String, String>>{};
  var _list = 0;
  var _ticks = 0;
  var _quiet = 0;
  var _total = 0;
  var _added = 0;
  var _removed = 0;
  var _failed = false;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watch();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _release();
    super.dispose();
  }

  /// Nothing is read while the app is not on screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _left = true;
      _clock?.cancel();
      _stop();
    } else if (state == AppLifecycleState.resumed) {
      //coming back counts as opening, but not after a glance elsewhere
      final since = DateTime.now().millisecondsSinceEpoch -
          (sp.getInt(kGroupsSyncDoneKey) ?? 0);
      if (_left && since >= const Duration(minutes: 5).inMilliseconds) {
        _onOpen = true;
      }
      _left = false;
      _watch();
    }
  }

  bool get _openRead =>
      _onOpen && (sp.getBool(kGroupsSyncOnOpenKey) ?? false);

  void _watch() {
    _clock?.cancel();
    //a few seconds first, so the opened screen loads before the lists, unless
    //the reader asked for them as soon as the app opens
    _clock = Timer(Duration(seconds: _openRead ? 1 : 5), () {
      _check();
      _clock = Timer.periodic(const Duration(minutes: 1), (_) => _check());
    });
  }

  void _check() {
    final due = groupsSyncDue(
      DateTime.now(),
      done: sp.getInt(kGroupsSyncDoneKey) ?? 0,
      tried: sp.getInt(_kTriedKey) ?? 0,
      interval: sp.getInt(kGroupsSyncIntervalKey) ?? 24 * 60,
      at: sp.getInt(kGroupsSyncAtKey),
      days: _savedDays(),
      waiting: (sp.getStringList(_kMissingKey) ?? []).isNotEmpty,
    );
    if (due || _openRead) start();
  }

  /// Offline, nothing is marked as tried, so the next look tries again.
  Future<bool> _online() async {
    try {
      final found = await InternetAddress.lookup('www.facebook.com')
          .timeout(const Duration(seconds: 5));
      return found.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// [manual] is the "update now" button, which reports how it went.
  Future<void> start({bool manual = false}) async {
    if (!(sp.getBool(kGroupsAutoSyncKey) ?? false)) return;
    if (manual) _manual = true;
    if (_web != null || _checking) return;
    _checking = true;
    final online = await _online();
    _checking = false;
    if (!mounted) return;
    if (!online) {
      if (_manual) showToast('لا يوجد اتصال بالإنترنت');
      _manual = false;
      return;
    }
    _list = 0;
    _total = 0;
    _added = 0;
    _removed = 0;
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(kDesktopAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => !r.isMainFrame ||
                  kPermittedHostnamesFb.any(Uri.parse(r.url).host.endsWith)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      );
    setState(() => _web = web);
    GroupsAutoSync.running.value = true;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _tick());
  }

  void _load() {
    _found.clear();
    _ticks = 0;
    _quiet = 0;
    _failed = false;
    _web?.loadRequest(Uri.parse(_lists[_list]));
  }

  Future<void> _tick() async {
    final web = _web;
    if (web == null || _busy) return;
    //switched off while reading
    if (!(sp.getBool(kGroupsAutoSyncKey) ?? false)) return _stop();
    _busy = true;
    try {
      final before = _found.length;
      var data = jsonDecode(
        '${await web.runJavaScriptReturningResult(kCollectPlaces)}',
      );
      if (data is String) data = jsonDecode(data);
      for (final item in (data as List).cast<Map<String, dynamic>>()) {
        final place = _found.putIfAbsent(
          item['url'] as String,
          () => {'name': '', 'image': ''},
        );
        for (final key in ['name', 'image']) {
          if (place[key]!.isEmpty) place[key] = item[key] as String;
        }
      }
      _quiet = _found.length == before ? _quiet + 1 : 0;
    } catch (e) {
      _quiet++;
      _failed = true;
      debugPrint('groups sync: $e');
    } finally {
      _busy = false;
    }
    if (!mounted || _web != web) return;
    _ticks++;
    //done after 10 quiet seconds, 30 with nothing at all, 3 minutes at most
    final done = _found.isEmpty ? _ticks >= 15 : _quiet >= 5;
    if (!done && _ticks < 90) return;
    //only a list read to its end can tell what is no longer in it
    await _finishList(web, full: done && _found.isNotEmpty && !_failed);
  }

  Future<void> _finishList(
    WebViewController web, {
    required bool full,
  }) async {
    _busy = true;
    try {
      await _save(full: full);
    } finally {
      _busy = false;
    }
    if (!mounted || _web != web) return;
    if (++_list < _lists.length) return _load();

    final now = DateTime.now().millisecondsSinceEpoch;
    await sp.setInt(_total > 0 ? kGroupsSyncDoneKey : _kTriedKey, now);
    _onOpen = false;
    //silent unless asked for, so it never gets in the way
    if (_manual) {
      showToast(
        _total > 0
            ? 'مجموعاتي: أُضيف $_added وحُذف $_removed'
            : 'تعذر قراءة المجموعات، تأكد من تسجيل الدخول',
      );
      _manual = false;
    }
    _stop();
  }

  Future<void> _save({required bool full}) async {
    final named = {
      for (final e in _found.entries)
        if (e.value['name']!.isNotEmpty) e.key: e.value,
    };
    _total += named.length;
    final links = PrefController.getGroupLinks();
    var seen = (sp.getStringList(kGroupsSyncSeenKey) ?? []).toSet();

    var removed = 0;
    if (full) {
      final result = syncRemovals(
        //a place still listed counts, even before its name is drawn
        present: _found.keys.map(groupsSyncKey).toSet(),
        seen: seen,
        missing: (sp.getStringList(_kMissingKey) ?? []).toSet(),
        groups: _list == 0,
      );
      final before = links.length;
      links.removeWhere(
        (l) => result.remove.contains(groupsSyncKey(l.url)),
      );
      removed = before - links.length;
      //forgotten too, so joining again adds it again
      seen = seen.difference(result.remove);
      await sp.setStringList(_kMissingKey, result.missing.toList());
    }

    final fresh = newSyncedPlaces(
      named.keys,
      saved: links.map((l) => l.url),
      seen: seen,
    );
    for (final url in fresh) {
      links.add(
        NamedFbLink.custom(customName: named[url]!['name'], url: url),
      );
    }
    if (fresh.isNotEmpty || removed > 0) {
      await PrefController.saveGroupLinks(links);
    }
    await sp.setStringList(
      kGroupsSyncSeenKey,
      {...seen, ...named.keys.map(groupsSyncKey)}.toList(),
    );
    _added += fresh.length;
    _removed += removed;
    if ((fresh.isEmpty && removed == 0) || !mounted) return;
    GroupsAutoSync.changes.value++;
    //pictures come after the names are already on screen
    unawaited(_saveIcons({for (final u in fresh) u: named[u]!['image']!}));
  }

  Future<void> _saveIcons(Map<String, String> icons) async {
    for (final e in icons.entries) {
      await LinkIcons.save(e.key, e.value);
    }
    GroupsAutoSync.changes.value++;
  }

  void _release() {
    _timer?.cancel();
    _timer = null;
    //an empty page runs no scripts and loads nothing
    _web?.loadRequest(Uri.parse('about:blank'));
    _web = null;
  }

  void _stop() {
    if (_web == null) return;
    _release();
    _manual = false;
    GroupsAutoSync.running.value = false;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return Stack(
      fit: StackFit.expand,
      children: [
        //full size, so the lists lay out and load more as they are scrolled
        if (web != null)
          ExcludeSemantics(
            key: const ValueKey('sync-web'),
            child: IgnorePointer(child: WebViewWidget(controller: web)),
          ),
        //the app itself is painted over it and gets every touch
        ColoredBox(
          key: const ValueKey('sync-child'),
          color: Theme.of(context).scaffoldBackgroundColor,
          child: widget.child,
        ),
      ],
    );
  }
}

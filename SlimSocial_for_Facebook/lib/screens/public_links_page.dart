import 'package:slimsocial_for_facebook/widgets/exit_button.dart';
import 'package:slimsocial_for_facebook/screens/settings_lock_page.dart';
import 'package:slimsocial_for_facebook/screens/groups_feed.dart';
import 'package:slimsocial_for_facebook/screens/places_control_page.dart';
import 'package:slimsocial_for_facebook/screens/backgrounds_page.dart';
import 'package:slimsocial_for_facebook/screens/import_groups_page.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'package:slimsocial_for_facebook/widgets/settings_gesture.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:slimsocial_for_facebook/widgets/groups_auto_sync.dart';

/// Whether [url] is a Facebook host the feed's webview is allowed to
/// navigate to, matching [onNavigationRequest]'s own allow-list
/// ([kPermittedHostnamesFb]). A link outside it (Meta's newsroom, the
/// developer site) would be bounced straight back out of the feed anyway,
/// so it is opened directly instead of pushing an empty feed screen.
bool _opensInFeed(String url) {
  final host = Uri.parse(url).host;
  return kPermittedHostnamesFb.any(host.endsWith);
}

/// The "advanced interface": a picker of named Facebook links, shown instead
/// of the raw urls they point to. Only genuinely public pages belong here —
/// see the note on [kDefaultPublicFbLinks] — plus whatever the reader has
/// added themselves after checking it loads without a prompt to sign in.
class PublicLinksPage extends ConsumerStatefulWidget {
  const PublicLinksPage({
    this.manage = false,
    this.groups = false,
    this.autoOpen = true,
    super.key,
  });

  /// Whether "my groups" may go straight to the place the reader chose.
  final bool autoOpen;

  /// "My groups": the same screen over its own list. Those links need the
  /// reader's Facebook sign-in.
  final bool groups;

  /// True only when opened from Settings: links can be added, edited, deleted.
  final bool manage;

  @override
  ConsumerState<PublicLinksPage> createState() => _PublicLinksPageState();
}

class _PublicLinksPageState extends ConsumerState<PublicLinksPage> {
  /// True while the rows can be dragged into a new order.
  bool _sorting = false;

  /// The saved address "my groups" opens on; none shows the list.
  static const _openKey = 'groups_open_url';

  /// True while going straight to the chosen place: the list is not drawn.
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    if (!widget.groups || widget.manage || !widget.autoOpen) return;
    //comes before the pinned link; "back" there returns to the list
    if (groupsOpenAsPosts) {
      _starting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await openGroupsFeed(context, instant: true);
        if (mounted) setState(() => _starting = false);
      });
      return;
    }
    final url = sp.getString(_openKey);
    if (url == null) return;
    for (final link in _customLinks) {
      if (link.url != url) continue;
      _starting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _openLink(link, instant: true);
        if (mounted) setState(() => _starting = false);
      });
      return;
    }
  }

  /// Without a transition the list never shows on the way to the page.
  Route<void> _route(Widget page, {required bool instant}) => instant
      ? PageRouteBuilder<void>(
          pageBuilder: (_, __, ___) => page,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        )
      : MaterialPageRoute<void>(builder: (_) => page);

  Future<void> _chooseStart() async {
    if (!await unlockSettingsIfNeeded(context) || !mounted) return;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final current = sp.getString(_openKey) ?? '';
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('عند فتح "مجموعاتي" اذهب إلى')),
                RadioListTile<String>(
                  title: const Text('القائمة (بدون فتح مباشر)'),
                  value: '',
                  groupValue: current,
                  onChanged: (v) => Navigator.pop(context, v),
                ),
                for (final link in _customLinks)
                  RadioListTile<String>(
                    title: Text(link.displayName()),
                    value: link.url,
                    groupValue: current,
                    onChanged: (v) => Navigator.pop(context, v),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen == null) return;
    if (chosen.isEmpty) {
      await sp.remove(_openKey);
    } else {
      await sp.setString(_openKey, chosen);
    }
    if (mounted) setState(() {});
  }

  /// Chosen in settings: hold a row and drag it, instead of the sort button.
  bool get _holdToSort => sp.getBool('links_reorder_hold') ?? false;

  /// The usual rows: a tap opens, holding one lifts it to be moved.
  Widget _holdList(List<NamedFbLink> links) => ReorderableListView.builder(
        padding: const EdgeInsets.only(top: 8, bottom: 88),
        buildDefaultDragHandles: false,
        itemCount: links.length,
        onReorder: _move,
        itemBuilder: (_, i) => ReorderableDelayedDragStartListener(
          key: ValueKey('$i ${links[i].url}'),
          index: i,
          child: _tile(i, links),
        ),
      );

  bool get _canSort =>
      widget.groups &&
      !widget.manage &&
      (sp.getBool('links_reorder') ?? false) &&
      _customLinks.length > 1;

  Future<void> _move(int from, int to) async {
    final links = _customLinks;
    //the list counts the place before the row is taken out
    if (to > from) to--;
    links.insert(to, links.removeAt(from));
    final saved = PrefController.saveGroupLinks(links);
    setState(() {});
    await saved;
  }

  Widget _sortList() => ReorderableListView.builder(
        buildDefaultDragHandles: false,
        itemCount: _customLinks.length,
        onReorder: _move,
        itemBuilder: (_, i) {
          final link = _customLinks[i];
          return ListTile(
            key: ValueKey('$i ${link.url}'),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: _avatar(link),
            title: Text(link.displayName()),
            trailing: ReorderableDragStartListener(
              index: i,
              child: const Icon(Icons.drag_handle),
            ),
          );
        },
      );

  List<NamedFbLink> get _customLinks => widget.groups
      ? PrefController.getGroupLinks()
      : PrefController.getCustomPublicLinks();

  String get _title =>
      widget.groups ? 'Facebook group' : 'public_links'.tr().capitalize();

  void _signIn() {
    ref
        .read(fbWebViewProvider.notifier)
        .updateUrl(PrefController.getHomePage());
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const HomePage(signIn: true)),
    );
  }

  void _refresh(Object? _) {
    if (mounted) setState(() {});
  }

  Future<void> _openLink(NamedFbLink link, {bool instant = false}) async {
    final kid = sp.getBool(widget.groups ? 'kid_groups' : 'kid_public_links') ??
        false;
    if (!widget.manage && (kid || (readOnlyPlaces() && _opensInFeed(link.url)))) {
      final saved = Uri.parse(link.url);
      // Saved links open here whatever their site, under the same limits.
      if (!(saved.scheme == 'https' || saved.scheme == 'http') ||
          saved.host.isEmpty) {
        showToast('هذا الرابط غير متاح في وضع القراءة');
        return;
      }
      await Navigator.of(context).push(
        _route(
          KidPage(url: saved.replace(scheme: 'https').toString()),
          instant: instant,
        ),
      );
      _refresh(null);
      return;
    }
    if (!_opensInFeed(link.url)) {
      unawaited(launchInAppUrl(context, link.url, trusted: true));
      return;
    }
    //sets the feed's starting address before the feed exists, exactly like a
    //link the OS handed the app does in main.dart
    LinkIcons.pending = link.url;
    ref.read(fbWebViewProvider.notifier).updateUrl(link.url);
    await Navigator.of(context).push(
      _route(const HomePage(), instant: instant),
    );
    _refresh(null);
  }

  /// Adds a link, or edits the one at [index]. Needs the settings PIN.
  Future<void> _editLink([int? index]) async {
    final old = index == null ? null : _customLinks[index];
    final nameController = TextEditingController(text: old?.displayName());
    final urlController =
        TextEditingController(text: old?.url ?? 'https://');

    final added = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: index == null
            ? Text('add_public_link'.tr())
            : const Text('تعديل الرابط'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: InputDecoration(labelText: 'link_name'.tr()),
              autofocus: true,
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(labelText: 'URL'),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('cancel'.tr().capitalize()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: index == null
                ? Text('add'.tr().capitalize())
                : const Text('حفظ'),
          ),
        ],
      ),
    );

    if (added != true) return;

    final name = nameController.text.trim();
    final url = urlController.text.trim();
    final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || !uri.hasScheme) {
      showToast('error_trylater'.tr());
      return;
    }

    if (widget.groups &&
        !(uri.host.endsWith('facebook.com') &&
            uri.path.length > 1)) {
      showToast('استخدم رابط مجموعة أو صفحة فيسبوك');
      return;
    }

    final link = NamedFbLink.custom(customName: name, url: uri.toString());
    if (widget.groups) {
      final links = _customLinks;
      index == null ? links.add(link) : links[index] = link;
      await PrefController.saveGroupLinks(links);
    } else if (index == null) {
      await PrefController.addCustomPublicLink(link);
    } else {
      await PrefController.updateCustomPublicLinkAt(index, link);
    }
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _removeCustomLink(int index) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الرابط؟'),
        content: Text(_customLinks[index].displayName()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('cancel'.tr().capitalize()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    if (widget.groups) {
      await PrefController.saveGroupLinks(_customLinks..removeAt(index));
    } else {
      await PrefController.removeCustomPublicLinkAt(index);
    }
    setState(() {});
  }

  static const _avatarColors = [
    Color(0xFF355CA8),
    Color(0xFF00796B),
    Color(0xFF8E4B8B),
    Color(0xFFB0562C),
    Color(0xFF546E7A),
  ];

  /// The link's picture, or its first letter on a colour that stays the same.
  Widget _avatar(NamedFbLink link) {
    final icon = LinkIcons.shown ? LinkIcons.of(link.url) : null;
    final name = link.displayName();
    final sum = name.runes.fold<int>(0, (a, b) => a + b);
    return CircleAvatar(
      radius: 28,
      backgroundColor: _avatarColors[sum % _avatarColors.length],
      // Decoded at the size it is shown, not at the size downloaded.
      foregroundImage: icon == null
          ? null
          : ResizeImage(MemoryImage(icon), width: 168),
      child: Text(
        name.isEmpty ? '' : String.fromCharCode(name.runes.first),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _kind(String url) {
    final uri = Uri.tryParse(url);
    final host = uri?.host ?? '';
    if (!_opensInFeed(url)) return host;
    if (uri!.path.startsWith('/groups/')) return 'مجموعة';
    return widget.groups ? 'صفحة' : 'فيسبوك';
  }

  Widget _tile(int i, List<NamedFbLink> links) {
    final link = links[i];
    final colors = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      // Flat: a shadow and clipping on every row slow the scrolling.
      elevation: 0,
      // White with a blue edge, so each card stands out on any background.
      color: light ? Colors.white : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.primary.withOpacity(0.35), width: 1.5),
      ),
      child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: _avatar(link),
      title: Text(
        link.displayName(),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Icon(
              _kind(link.url) == 'مجموعة' ? Icons.groups : Icons.flag,
              size: 16,
              color: colors.primary,
            ),
            const SizedBox(width: 6),
            Flexible(child: Text(_kind(link.url), maxLines: 1)),
            if (widget.groups && sp.getString(_openKey) == link.url) ...[
              const SizedBox(width: 10),
              Icon(Icons.push_pin, size: 16, color: colors.primary),
            ],
          ],
        ),
      ),
      onTap: () => _openLink(link),
      trailing: !widget.manage
          ? Icon(Icons.chevron_right, color: colors.outline)
          : PopupMenuButton<bool>(
              onSelected: (edit) => edit ? _editLink(i) : _removeCustomLink(i),
              itemBuilder: (_) => const [
                PopupMenuItem(value: true, child: Text('تعديل')),
                PopupMenuItem(value: false, child: Text('حذف')),
              ],
            ),
      ),
    );
  }

  /// Follows the automatic reading: redraws after a change, with a thin bar
  /// while it runs.
  Widget _synced(Widget Function() body) => !widget.groups
      ? body()
      : ListenableBuilder(
          listenable: Listenable.merge(
            [GroupsAutoSync.running, GroupsAutoSync.changes],
          ),
          builder: (_, __) => Column(
            children: [
              if (GroupsAutoSync.running.value) const LinearProgressIndicator(),
              Expanded(child: body()),
            ],
          ),
        );

  @override
  Widget build(BuildContext context) {
    // Read once here, not again for every row.
    final links = _customLinks;
    if (_starting) {
      return Scaffold(
        backgroundColor: background('bg_groups'),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      // The original white is replaced here by a blue grey behind the cards.
      backgroundColor: background(widget.groups ? 'bg_groups' : 'bg_app') ??
          (Theme.of(context).brightness == Brightness.light
              ? const Color(0xFFDFE4EE)
              : null),
      appBar: AppBar(
        title: widget.manage
            ? Text(_title)
            : SettingsGesture(
                onClosed: () => setState(() {}),
                child: Text(_title),
              ),
        actions: [
          if (widget.groups &&
              links.isNotEmpty &&
              (sp.getBool('show_pin_button') ?? true))
            IconButton(
              tooltip: 'فتح مباشر',
              icon: Icon(
                sp.getString(_openKey) == null
                    ? Icons.push_pin_outlined
                    : Icons.push_pin,
              ),
              onPressed: _chooseStart,
            ),
          if (_canSort && !_holdToSort)
            IconButton(
              tooltip: _sorting ? 'تم' : 'ترتيب',
              icon: Icon(_sorting ? Icons.check : Icons.swap_vert),
              onPressed: () => setState(() => _sorting = !_sorting),
            ),
          if (widget.groups && (sp.getBool(kGroupsAutoSyncKey) ?? false))
            IconButton(
              tooltip: 'تحديث المجموعات الآن',
              icon: const Icon(Icons.sync),
              onPressed: () =>
                  GroupsAutoSync.host.currentState?.start(manual: true),
            ),
          if (!widget.manage && widget.groups && groupsFeedEnabled)
            IconButton(
              tooltip: 'منشورات المجموعات',
              icon: const Icon(Icons.dynamic_feed),
              onPressed: () => openGroupsFeed(context),
            ),
          if (widget.manage && widget.groups)
            IconButton(
              tooltip: 'استيراد من حسابي',
              icon: const Icon(Icons.group_add),
              onPressed: () => Navigator.of(context)
                  .push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ImportGroupsPage(),
                    ),
                  )
                  .then(_refresh),
            ),
          if (widget.manage && widget.groups)
            IconButton(
              tooltip: 'تسجيل الدخول إلى فيسبوك',
              icon: const Icon(Icons.login),
              onPressed: _signIn,
            ),
          if (!widget.manage) const ExitButton(),
        ],
      ),
      floatingActionButton: widget.manage
          ? FloatingActionButton(
              onPressed: _editLink,
              child: const Icon(Icons.add),
            )
          : null,
      body: _synced(() {
        final links = _customLinks;
        return links.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  widget.manage
                      ? 'لا توجد روابط. أضف أول رابط بالزر +'
                      : 'لا توجد روابط. أضفها من الإعدادات',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _canSort && _holdToSort
          ? _holdList(links)
          : _sorting && _canSort
          ? _sortList()
          : ListView.builder(
              // Room for the add button under the last row.
              padding: const EdgeInsets.only(top: 8, bottom: 88),
              itemCount: links.length,
              itemBuilder: (_, i) => _tile(i, links),
            );
      }),
    );
  }
}

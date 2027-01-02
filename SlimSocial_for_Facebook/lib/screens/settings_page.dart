import 'package:slimsocial_for_facebook/utils/settings_backup.dart';
import 'package:slimsocial_for_facebook/widgets/exit_button.dart';
import 'package:slimsocial_for_facebook/screens/bar_buttons_page.dart';
import 'package:slimsocial_for_facebook/screens/places_control_page.dart';
import 'package:slimsocial_for_facebook/screens/groups_feed.dart';
import 'package:slimsocial_for_facebook/screens/settings_order_page.dart';
import 'package:slimsocial_for_facebook/screens/backgrounds_page.dart';
import 'package:slimsocial_for_facebook/screens/main_screen.dart';
import 'package:slimsocial_for_facebook/screens/link_icons_refresh_page.dart';
import 'package:slimsocial_for_facebook/utils/link_icons.dart';
import 'package:slimsocial_for_facebook/widgets/settings_gesture.dart';
import 'package:slimsocial_for_facebook/screens/blocked_words_page.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';
import 'package:slimsocial_for_facebook/screens/control_center_page.dart';
import 'package:slimsocial_for_facebook/screens/hide_list_page.dart';
import 'package:slimsocial_for_facebook/utils/suggestions_filter.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_jailbreak_detection/flutter_jailbreak_detection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:restart_app/restart_app.dart';
import 'package:settings_ui/settings_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/public_links_page.dart';
import 'package:slimsocial_for_facebook/services/store.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';
import 'package:slimsocial_for_facebook/utils/js.dart';
import 'package:slimsocial_for_facebook/utils/permission_gate.dart';
import 'package:slimsocial_for_facebook/utils/settings_lock.dart';
import 'package:slimsocial_for_facebook/utils/telemetry.dart';
import 'package:slimsocial_for_facebook/utils/user_agent.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:slimsocial_for_facebook/widgets/pattern_pad.dart';
import 'package:slimsocial_for_facebook/widgets/settings_cards.dart';
import 'package:slimsocial_for_facebook/widgets/supporter_tile.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:slimsocial_for_facebook/widgets/groups_auto_sync.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const _mainScreens = {
    'feed': 'فيسبوك',
    'links': 'الروابط العامة',
    'groups': 'مجموعاتي',
  };

  bool isDev = false;

  //sections the reader tapped, so they differ from the fold-all setting
  final _toggled = <String>{};

  //one OS permission dialog at a time: a second request while the first is
  //still up is refused by permission_handler with an exception that used to
  //take this screen down (SLIMSOCIAL-V)
  final _permissionGate = PermissionRequestGate();

  //photosPermission is deliberately absent: the file chooser no longer gates on
  //it. Permission.photos maps to READ_MEDIA_IMAGES, which only exists from API
  //33, so below that it could never be granted and the gate blocked uploads
  //outright. The SpKeys constant is kept — the key still exists on ~925k
  //installs — but nothing reads it any more.
  final Map<String, Permission> permissions = const {
    SpKeys.gpsPermission: Permission.locationWhenInUse,
    SpKeys.cameraPermission: Permission.camera,
  };

  @override
  void initState() {
    _updatePermissionsToggle();

    _checkDev();

    //Play is the truth about the subscription: it may have lapsed or been
    //bought on another device since the flag was saved
    unawaited(storeServices.restoreSupporter());

    super.initState();
  }

  Future<void> _checkDev() async {
    final _isDev = await FlutterJailbreakDetection.developerMode;
    setState(() {
      isDev = _isDev;
    });
  }

  /// Asks which method to use, then for a new PIN or pattern (and, if a lock
  /// is already set, for it first) and saves it. Returns whether a lock now
  /// protects the settings screen, either because this call set one or because
  /// one was already in place and the reader backed out of changing it.
  Future<bool> _setSettingsPin({bool isChange = false}) async {
    if (isChange || SettingsLock.isEnabled()) {
      final currentOk = await _promptForCurrentPin();
      if (currentOk != true) return SettingsLock.isEnabled();
    }
    if (!mounted) return SettingsLock.isEnabled();

    final type = await _chooseLockType();
    if (type == null || !mounted) return SettingsLock.isEnabled();
    if (type == LockType.pattern) return _setSettingsPattern();

    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('set_settings_pin'.tr()),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('settings_pin_requirements'.tr(
                args: ['${SettingsLock.minLength}', '${SettingsLock.maxLength}'],
              )),
              const SizedBox(height: 12),
              TextField(
                controller: pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: SettingsLock.maxLength,
                decoration: InputDecoration(
                  labelText: 'new_pin'.tr(),
                  counterText: '',
                ),
                autofocus: true,
              ),
              TextField(
                controller: confirmController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: SettingsLock.maxLength,
                decoration: InputDecoration(
                  labelText: 'confirm_pin'.tr(),
                  counterText: '',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('cancel'.tr().capitalize()),
            ),
            FilledButton(
              onPressed: () {
                final pin = pinController.text.trim();
                final confirm = confirmController.text.trim();
                if (!SettingsLock.isValidPin(pin)) {
                  setDialogState(() => error = 'pin_invalid'.tr());
                  return;
                }
                if (pin != confirm) {
                  setDialogState(() => error = 'pin_mismatch'.tr());
                  return;
                }
                Navigator.of(context).pop(true);
              },
              child: Text('save'.tr().capitalize()),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await SettingsLock.setPin(pinController.text.trim());
      showToast('pin_saved'.tr());
      return true;
    }
    return SettingsLock.isEnabled();
  }

  /// Lets the reader pick between a PIN and a pattern; `null` if dismissed.
  Future<LockType?> _chooseLockType() {
    return showDialog<LockType>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('choose_lock_type'.tr()),
        children: [
          ListTile(
            leading: const Icon(Icons.pin),
            title: Text('lock_type_pin'.tr()),
            onTap: () => Navigator.of(context).pop(LockType.pin),
          ),
          ListTile(
            leading: const Icon(Icons.pattern),
            title: Text('lock_type_pattern'.tr()),
            onTap: () => Navigator.of(context).pop(LockType.pattern),
          ),
        ],
      ),
    );
  }

  /// Has the new pattern drawn twice and saves it if both match.
  Future<bool> _setSettingsPattern() async {
    String? first;
    String? error;

    final pattern = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text('set_settings_pattern'.tr()),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                first == null
                    ? 'pattern_requirements'
                        .tr(args: ['${SettingsLock.minPatternDots}'])
                    : 'confirm_pattern'.tr(),
                textAlign: TextAlign.center,
              ),
              PatternPad(
                onCompleted: (drawn) {
                  if (first == null) {
                    setDialogState(() {
                      if (drawn.length < SettingsLock.minPatternDots) {
                        error = 'pattern_too_short'.tr();
                      } else {
                        first = drawn;
                        error = null;
                      }
                    });
                  } else if (drawn == first) {
                    Navigator.of(context).pop(drawn);
                  } else {
                    setDialogState(() {
                      first = null;
                      error = 'pattern_mismatch'.tr();
                    });
                  }
                },
              ),
              if (error != null)
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('cancel'.tr().capitalize()),
            ),
          ],
        ),
      ),
    );

    if (pattern != null) {
      await SettingsLock.setPattern(pattern);
      showToast('pattern_saved'.tr());
    }
    return SettingsLock.isEnabled();
  }

  /// Confirms the current PIN or pattern, then removes the lock. Returns whether the
  /// lock is now off; `false` means it is still in place (wrong PIN, or the
  /// reader backed out).
  Future<bool> _removeSettingsPin() async {
    final ok = await _promptForCurrentPin();
    if (ok != true) return SettingsLock.isEnabled();
    await SettingsLock.clearPin();
    showToast('lock_removed'.tr());
    return false;
  }

  /// Shows a PIN field or a pattern grid, whichever the lock uses, and returns
  /// whether the entry matched. `null`/`false` both mean "did not pass";
  /// callers only check truthiness.
  Future<bool?> _promptForCurrentPin() async {
    if (SettingsLock.type == LockType.pattern) {
      return _promptForCurrentPattern();
    }

    final controller = TextEditingController();
    String? error;

    return showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('enter_current_pin'.tr()),
          content: TextField(
            controller: controller,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: SettingsLock.maxLength,
            autofocus: true,
            decoration: InputDecoration(counterText: '', errorText: error),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('cancel'.tr().capitalize()),
            ),
            FilledButton(
              onPressed: () {
                if (!SettingsLock.verify(controller.text.trim())) {
                  setDialogState(() => error = 'wrong_pin'.tr());
                  return;
                }
                Navigator.of(context).pop(true);
              },
              child: Text('ok'.tr().capitalize()),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _promptForCurrentPattern() {
    String? error;

    return showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text('enter_current_pattern'.tr()),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PatternPad(
                onCompleted: (drawn) {
                  if (!SettingsLock.verify(drawn)) {
                    setDialogState(() => error = 'wrong_pattern'.tr());
                    return;
                  }
                  Navigator.of(context).pop(true);
                },
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('cancel'.tr().capitalize()),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kSettingsBackground,
      appBar: AppBar(
        backgroundColor: kSettingsBackground,
        foregroundColor: Colors.white,
        title: Text('settings'.tr().capitalize()),
        actions: [
          const ExitButton(),
          IconButton(
            tooltip: _collapsed ? 'فتح كل الأقسام' : 'طي الأقسام',
            icon: Icon(_collapsed ? Icons.unfold_more : Icons.unfold_less),
            onPressed: () async {
              await sp.setBool('settings_collapsed', !_collapsed);
              if (mounted) setState(_toggled.clear);
            },
          ),
          IconButton(
            tooltip: 'ترتيب الأقسام',
            icon: const Icon(Icons.swap_vert),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsOrderPage(),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      //edge-to-edge is enforced from target sdk 35+, so the transparent
      //navigation bar overlays the page; the app bar already covers the top
      body: SafeArea(
        top: false,
        child: Theme(
          data: ThemeData.dark(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              const SupporterTile(),
            ..._ordered({
            'kid': SettingsSection(
              title: const Text('وضع الطفل والحماية'),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  onPressed: (context) async {
                    if (!SettingsLock.isEnabled()) {
                      showToast('عيّن رمز قفل الإعدادات أولاً');
                      return;
                    }
                    await sp.setBool('kid_mode', true);
                    if (!context.mounted) return;
                    await Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: 'kid'),
                        builder: (_) => const KidPage(),
                      ),
                      (route) => false,
                    );
                  },
                  leading: const Icon(Icons.child_care),
                  title: const Text('تشغيل وضع الطفل'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    if (value && !SettingsLock.isEnabled()) {
                      showToast('عيّن رمز قفل الإعدادات أولاً');
                      return;
                    }
                    if (value &&
                        PrefController.mainScreen() != 'groups' &&
                        !(sp.getBool('kid_groups') ?? false) &&
                        !(sp.getBool('kid_public_links') ?? false)) {
                      showToast('اختر واجهة مجموعاتي أو شغّل وضع الطفل أولاً');
                      return;
                    }
                    setState(() {
                      sp.setBool('kid_only_saved', value);
                    });
                  },
                  initialValue: sp.getBool('kid_only_saved') ?? false,
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('منع الصفحة الرئيسية'),
                  description: const Text('مجموعاتي وصفحاتي فقط، في واجهتها ووضع الطفل'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    if (value && !SettingsLock.isEnabled()) {
                      showToast('عيّن رمز قفل الإعدادات أولاً');
                      return;
                    }
                    setState(() {
                      sp.setBool('kid_groups', value);
                    });
                  },
                  initialValue: sp.getBool('kid_groups') ?? false,
                  leading: const Icon(Icons.child_friendly),
                  title: const Text('وضع الطفل في مجموعاتي'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    if (value && !SettingsLock.isEnabled()) {
                      showToast('عيّن رمز قفل الإعدادات أولاً');
                      return;
                    }
                    setState(() {
                      sp.setBool('kid_public_links', value);
                    });
                  },
                  initialValue: sp.getBool('kid_public_links') ?? false,
                  leading: const Icon(Icons.child_friendly),
                  title: const Text('وضع الطفل في الروابط العامة'),
                  description: const Text('تُفتح الروابط للتصفح المقيد فقط'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('kid_video', value);
                    });
                  },
                  initialValue: sp.getBool('kid_video') ?? false,
                  leading: const Icon(Icons.play_circle_outline),
                  title: const Text('تشغيل الفيديو في وضع الطفل'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('block_external', value);
                    });
                  },
                  initialValue: sp.getBool('block_external') ?? false,
                  leading: const Icon(Icons.link_off),
                  title: const Text('حجب الروابط خارج فيسبوك'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) async {
                    value
                        ? await _setSettingsPin()
                        : await _removeSettingsPin();
                    //also after removal, so the switch shows the new state
                    if (!mounted) return;
                    setState(() {});
                  },
                  initialValue: SettingsLock.isEnabled(),
                  leading: const Icon(Icons.lock_outline),
                  title: Text('lock_settings'.tr()),
                  description: Text('lock_settings_desc'.tr()),
                ),
                if (SettingsLock.isEnabled())
                  SettingsTile.navigation(
                    onPressed: (context) async {
                      final changed = await _setSettingsPin(isChange: true);
                      if (!mounted || !changed) return;
                      setState(() {});
                    },
                    leading: const Icon(Icons.password),
                    title: Text('change_settings_lock'.tr()),
                  ),
              ],
            ),
            'links': SettingsSection(
              title: const Text('مجموعاتي والروابط'),
              tiles: <SettingsTile>[
                SettingsTile.switchTile(
                  onToggle: (value) {
                    //like kid mode: its limits mean little without a lock
                    if (value && !SettingsLock.isEnabled()) {
                      showToast('عيّن رمز قفل الإعدادات أولاً');
                      return;
                    }
                    setState(() {
                      sp.setBool(kGroupsAsPostsKey, value);
                    });
                  },
                  initialValue: groupsOpenAsPosts,
                  leading: const Icon(Icons.view_stream_outlined),
                  title: const Text('واجهة مجموعاتي هي صفحة المنشورات'),
                  description: const Text(
                    'تفتح مجموعاتي على المنشورات مباشرة، '
                    'وزر الرجوع يعرض قائمة المجموعات. '
                    'تعمل حتى مع منع الصفحة الرئيسية، وبقواعد وضع الطفل',
                  ),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(kGroupsAutoSyncKey, value);
                      //switched on again: read now, deleted ones come back
                      if (value) {
                        sp
                          ..remove(kGroupsSyncDoneKey)
                          ..remove(kGroupsSyncSeenKey);
                      }
                    });
                  },
                  initialValue: sp.getBool(kGroupsAutoSyncKey) ?? false,
                  leading: const Icon(Icons.sync),
                  title: const Text('إضافة كل المجموعات والصفحات تلقائيًا'),
                  description: const Text(
                    'وتحذف ما غادرته أو ألغيت الإعجاب به، '
                    'في الخلفية أثناء فتح التطبيق',
                  ),
                ),
                if (sp.getBool(kGroupsAutoSyncKey) ?? false)
                  SettingsTile.switchTile(
                    onToggle: (value) {
                      setState(() {
                        sp.setBool(kGroupsSyncOnOpenKey, value);
                      });
                    },
                    initialValue: sp.getBool(kGroupsSyncOnOpenKey) ?? false,
                    leading: const Icon(Icons.bolt),
                    title: const Text('إضافة فورية عند فتح التطبيق'),
                    description: const Text(
                      'يبحث مع كل فتح للتطبيق، إضافة إلى الوقت المحدد',
                    ),
                  ),
                if (sp.getBool(kGroupsAutoSyncKey) ?? false)
                  SettingsTile.navigation(
                    onPressed: (context) async {
                      await chooseGroupsSyncTiming(context);
                      if (mounted) setState(() {});
                    },
                    leading: const Icon(Icons.schedule),
                    title: const Text('وقت البحث التلقائي'),
                    description: Text(groupsSyncTimingLabel()),
                  ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('show_pin_button', value);
                    });
                  },
                  initialValue: sp.getBool('show_pin_button') ?? true,
                  title: const Text('رمز التثبيت في "مجموعاتي"'),
                  description: const Text(
                    'إخفاؤه لا يلغي صفحة البداية التي اخترتها',
                  ),
                  leading: const Icon(Icons.push_pin_outlined),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(kGroupsFeedKey, value);
                    });
                  },
                  initialValue: sp.getBool(kGroupsFeedKey) ?? false,
                  leading: const Icon(Icons.dynamic_feed),
                  title: const Text('إظهار منشورات المجموعات'),
                  description: const Text(
                    'صفحة فيسبوك الأصلية لكل مجموعاتك، للتمرير فقط. '
                    'تختفي عند تفعيل منع الصفحة الرئيسية',
                  ),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('links_reorder', value);
                    });
                  },
                  initialValue: sp.getBool('links_reorder') ?? false,
                  leading: const Icon(Icons.swap_vert),
                  title: const Text('ترتيب المجموعات والصفحات'),
                  description: const Text(
                    'يظهر زر الترتيب في شاشة مجموعاتي، ويختفي عند الإيقاف',
                  ),
                ),
                if (sp.getBool('links_reorder') ?? false)
                  SettingsTile.navigation(
                    onPressed: _chooseSortMethod,
                    leading: const Icon(Icons.touch_app),
                    title: const Text('طريقة الترتيب'),
                    description: Text(
                      (sp.getBool('links_reorder_hold') ?? false)
                          ? 'ضغط مطول ثم سحب'
                          : 'زر الترتيب',
                    ),
                  ),
                if (groupsFeedEnabled)
                  SettingsTile.navigation(
                    onPressed: openGroupsFeed,
                    leading: const Icon(Icons.article_outlined),
                    title: const Text('فتح منشورات المجموعات (مقيدة)'),
                  ),
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PlacesControlPage(),
                    ),
                  ),
                  leading: const Icon(Icons.chrome_reader_mode_outlined),
                  title: const Text('تحكم المجموعات والصفحات'),
                  description: const Text('الوضع الصافي للقراءة فقط'),
                ),
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const PublicLinksPage(manage: true, groups: true),
                    ),
                  ),
                  leading: const Icon(Icons.groups),
                  title: const Text('مجموعاتي'),
                ),
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const PublicLinksPage(manage: true),
                    ),
                  ),
                  leading: const Icon(Icons.link),
                  title: Text('public_links'.tr().capitalize()),
                  description: Text('public_links_desc'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(LinkIcons.showKey, value);
                    });
                  },
                  initialValue: LinkIcons.shown,
                  leading: const Icon(Icons.account_circle_outlined),
                  title: const Text('إظهار صور الروابط'),
                ),
                SettingsTile.navigation(
                  onPressed: (context) {
                    if (!LinkIcons.shown) {
                      showToast('شغّل إظهار صور الروابط أولاً');
                      return;
                    }
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LinkIconsRefreshPage(),
                      ),
                    );
                  },
                  leading: const Icon(Icons.sync),
                  title: const Text('تحديث صور كل الروابط'),
                ),
              ],
            ),
            'hide': SettingsSection(
              title: const Text('الإخفاء والحظر'),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const ControlCenterPage(),
                    ),
                  ),
                  leading: const Icon(Icons.tune),
                  title: const Text('مركز التحكم'),
                ),
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const HideListPage(),
                    ),
                  ),
                  leading: const Icon(Icons.visibility_off_outlined),
                  title: const Text('قائمة الإخفاء'),
                ),
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const BlockedWordsPage(),
                    ),
                  ),
                  leading: const Icon(Icons.block),
                  title: const Text('الكلمات المحظورة'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) async {
                    setState(() {
                      sp.setBool(SpKeys.hideAds, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: sp.getBool(SpKeys.hideAds) ?? true,
                  leading: const Icon(Icons.hide_source),
                  title: Text('hide_ads'.tr()),
                  description: Text(
                    'ads_blocked_count'
                        .tr(args: ['${PrefController.getAdsBlockedTotal()}']),
                  ),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.hidePeopleYouMayKnow, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue:
                      sp.getBool(SpKeys.hidePeopleYouMayKnow) ?? false,
                  leading: const Icon(Icons.person_off_outlined),
                  title: Text('hide_people_you_may_know'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(kHideSuggestionsKey, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: sp.getBool(kHideSuggestionsKey) ?? true,
                  leading: const Icon(Icons.group_off_outlined),
                  title: const Text('إخفاء اقتراحات المجموعات'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.hideStoriesCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.hideStoriesCss.isEnabled(),
                  title: Text(CustomCss.hideStoriesCss.key.tr()),
                  leading: const Icon(Icons.hide_image),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.hideReelsCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.hideReelsCss.isEnabled(),
                  title: Text(CustomCss.hideReelsCss.key.tr()),
                  leading: const Icon(Icons.video_library_outlined),
                ),
                if (sp.getBool('weak_net_shown') ?? false)
                  SettingsTile.switchTile(
                    onToggle: (value) {
                      setState(() {
                        sp.setBool('weak_net', value);
                      });
                      ref.invalidate(fbWebViewProvider);
                    },
                    initialValue: sp.getBool('weak_net') ?? false,
                    title: const Text('وضع الإنترنت الضعيف'),
                    description: const Text('يخفي الصور ويوقف الفيديوهات'),
                    leading: const Icon(Icons.network_check),
                  ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.hideImagesCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.hideImagesCss.isEnabled(),
                  title: Text(CustomCss.hideImagesCss.key.tr()),
                  description: Text('hide_images_desc'.tr()),
                  leading: const Icon(Icons.hide_image_outlined),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.hideVideosCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.hideVideosCss.isEnabled(),
                  title: Text(CustomCss.hideVideosCss.key.tr()),
                  description: Text('hide_videos_desc'.tr()),
                  leading: const Icon(Icons.videocam_off_outlined),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.hideFeedCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.hideFeedCss.isEnabled(),
                  title: Text(CustomCss.hideFeedCss.key.tr()),
                  //spelled out because the row hides the main screen of the app,
                  //and the title alone does not say what is left
                  description: Text('hide_feed_desc'.tr()),
                  leading: const Icon(Icons.newspaper_outlined),
                ),
              ],
            ),
            'style': SettingsSection(
              title: const Text('المظهر والخلفيات'),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const BarButtonsPage(),
                    ),
                  ),
                  leading: const Icon(Icons.smart_button_outlined),
                  title: const Text('أزرار الشريط العلوي'),
                ),
                SettingsTile.navigation(
                  onPressed: (context) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const BackgroundsPage(),
                    ),
                  ),
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('الخلفيات'),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.darkThemeCss.key, value);
                    });
                    //set dark theme

                    final newTheme = value ? ThemeMode.dark : ThemeMode.light;
                    SlimSocialApp.of(context).changeTheme(newTheme);
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.darkThemeCss.isEnabled(),
                  title: Text(CustomCss.darkThemeCss.key.tr()),
                  leading: const Icon(Icons.format_paint),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.fixedBarCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.fixedBarCss.isEnabled(),
                  leading: const Icon(Icons.vertical_align_top),
                  title: Text(CustomCss.fixedBarCss.key.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.centerTextPostsCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.centerTextPostsCss.isEnabled(),
                  title: Text(CustomCss.centerTextPostsCss.key.tr()),
                  leading: const Icon(Icons.format_align_center),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(CustomCss.addSpaceBetweenPostsCss.key, value);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: CustomCss.addSpaceBetweenPostsCss.isEnabled(),
                  title: Text(CustomCss.addSpaceBetweenPostsCss.key.tr()),
                  leading: const Icon(Icons.format_line_spacing),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.format_size),
                  title: Text('text_zoom'.tr()),
                  description: Text('text_zoom_desc'.tr()),
                  trailing: Text("${PrefController.getTextZoom()}%"),
                  onPressed: (context) async {
                    await showTextZoomDialog();
                    setState(() {});
                    //the webview re-reads the zoom while the page reloads
                    ref.invalidate(fbWebViewProvider);
                  },
                ),
              ],
            ),
            'interface': SettingsSection(
              title: const Text('الواجهة والدخول'),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  onPressed: (context) async {
                    final current = PrefController.mainScreen();
                    final chosen = await showDialog<String>(
                      context: context,
                      builder: (context) => SimpleDialog(
                        title: const Text('الواجهة الرئيسية'),
                        children: [
                          for (final e in _mainScreens.entries)
                            RadioListTile<String>(
                              value: e.key,
                              groupValue: current,
                              title: Text(e.value),
                              onChanged: (v) => Navigator.of(context).pop(v),
                            ),
                        ],
                      ),
                    );
                    if (chosen == null || chosen == current) return;
                    await sp.setString('main_screen', chosen);
                    if (!context.mounted) return;
                    await Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute<void>(builder: (_) => mainScreen()),
                      (route) => false,
                    );
                  },
                  leading: const Icon(Icons.dashboard_customize_outlined),
                  title: const Text('الواجهة الرئيسية'),
                  description: Text(_mainScreens[PrefController.mainScreen()]!),
                ),
                SettingsTile.navigation(
                  onPressed: (context) async {
                    final current =
                        sp.getBool(SettingsGesture.prefKey) ?? true;
                    final byTaps = await showDialog<bool>(
                      context: context,
                      builder: (context) => SimpleDialog(
                        title: const Text('طريقة فتح الإعدادات'),
                        children: [
                          for (final taps in const [false, true])
                            RadioListTile<bool>(
                              value: taps,
                              groupValue: current,
                              title: Text(
                                taps
                                    ? '10 نقرات متتالية'
                                    : 'ضغطة مطولة',
                              ),
                              onChanged: (v) => Navigator.of(context).pop(v),
                            ),
                        ],
                      ),
                    );
                    if (byTaps == null) return;
                    await sp.setBool(SettingsGesture.prefKey, byTaps);
                    if (mounted) setState(() {});
                  },
                  leading: const Icon(Icons.touch_app),
                  title: const Text('طريقة فتح الإعدادات'),
                  description: Text(
                    (sp.getBool(SettingsGesture.prefKey) ?? true)
                        ? '10 نقرات متتالية على عنوان الشريط العلوي'
                        : 'ضغطة مطولة على عنوان الشريط العلوي',
                  ),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('show_login', value);
                    });
                  },
                  initialValue: sp.getBool('show_login') ?? false,
                  leading: const Icon(Icons.login),
                  title: const Text('إظهار صفحة تسجيل الدخول'),
                ),
              ],
            ),
            'facebook': SettingsSection(
              title: const Text('فيسبوك والتصفح'),
              tiles: <SettingsTile>[
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.enableMessenger, value);
                    });
                  },
                  initialValue: sp.getBool(SpKeys.enableMessenger) ?? false,
                  leading: const Icon(Icons.messenger),
                  title: Text('enable_messenger'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.startOnMessenger, value);
                    });
                  },
                  initialValue: sp.getBool(SpKeys.startOnMessenger) ?? false,
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: Text('start_on_messenger'.tr()),
                  description: Text('start_on_messenger_desc'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.recentFirst, value);
                    });
                    ref
                        .read(fbWebViewProvider.notifier)
                        .updateUrl(PrefController.getHomePage());
                  },
                  initialValue: sp.getBool(SpKeys.recentFirst),
                  leading: const Icon(Icons.rss_feed),
                  title: Text('recent_first'.tr()),
                  // Facebook's current mobile layout drops `?sk=h_chr`, so the
                  // toggle only reorders the feed on the desktop site (#366).
                  description: (sp.getBool(SpKeys.useDesktopSite) ?? false)
                      ? null
                      : Text('recent_first_desc'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.useMbasic, value);
                    });
                    ref
                        .read(fbWebViewProvider.notifier)
                        .updateUrl(PrefController.getHomePage());
                    Restart.restartApp();
                  },
                  initialValue: sp.getBool(SpKeys.useMbasic) ?? false,
                  leading: const Icon(Icons.abc),
                  title: Text('use_mbasic'.tr()),
                  description: Text('use_mbasic_desc'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.useDesktopSite, value);
                    });
                    showToast("rebooting".tr());
                    Restart.restartApp();
                  },
                  initialValue: sp.getBool(SpKeys.useDesktopSite) ?? false,
                  leading: const Icon(Icons.desktop_windows_outlined),
                  title: Text('use_desktop_site'.tr()),
                  description: Text('use_desktop_site_desc'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool(SpKeys.useSystemBrowser, value);
                    });
                  },
                  initialValue: sp.getBool(SpKeys.useSystemBrowser) ?? false,
                  leading: const Icon(Icons.open_in_browser),
                  title: Text('use_system_browser'.tr()),
                  description: Text('use_system_browser_desc'.tr()),
                ),
              ],
            ),
            'permissions': SettingsSection(
              title: Text('permissions'.tr().capitalize()),
              tiles: <SettingsTile>[
                SettingsTile.switchTile(
                  onToggle: (value) async {
                    const Permission permission = Permission.locationWhenInUse;

                    //for gps I don't care about updating value, because the webview can block it anyway
                    await handlePermission(value, permission);

                    setState(() {
                      sp.setBool(SpKeys.gpsPermission, value);
                    });
                    if (value == false) {
                      //restart so the weview is blocked
                      showToast("rebooting".tr());
                      Restart.restartApp();
                    }
                  },
                  //fixme bug on sp, I shoudl use the permission handler .isgranted
                  initialValue: sp.getBool(SpKeys.gpsPermission) ?? false,
                  leading: const Icon(Icons.gps_fixed),
                  title: Text('gps_permission'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) async {
                    final wanted = value;
                    final granted =
                        await handlePermission(wanted, Permission.camera);

                    //Turning on: the OS decides, so store what it actually
                    //granted. Turning off: the user's intent wins.
                    //handlePermission returns isGranted, and an OS grant
                    //survives until it is revoked in system settings, so
                    //storing it here would pin the switch on and make it
                    //impossible to turn off.
                    final stored = wanted && granted;

                    if (!mounted) return;
                    setState(() {
                      sp.setBool(SpKeys.cameraPermission, stored);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  //fixme bug on sp, I shoudl use the permission handler .isgranted
                  initialValue: sp.getBool(SpKeys.cameraPermission) ?? false,
                  leading: const Icon(Icons.camera_alt),
                  title: Text('camera_permission'.tr()),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) async {
                    await Telemetry.setEnabled(value);
                    //Telemetry owns the stored value, so re-read it instead of
                    //assuming the toggle took effect
                    setState(() {});
                  },
                  initialValue: Telemetry.isEnabled,
                  leading: const Icon(Icons.bug_report_outlined),
                  title: Text('telemetry_reports'.tr()),
                  description: Text('telemetry_reports_desc'.tr()),
                ),
              ],
            ),
            'advanced': SettingsSection(
              title: Text('advanced'.tr().capitalize()),
              tiles: <SettingsTile>[
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('video_seek', value);
                    });
                  },
                  initialValue: sp.getBool('video_seek') ?? false,
                  title: const Text('شريط تقديم وترجيع الفيديو'),
                  description: const Text('في شاشة القراءة ووضع الطفل'),
                  leading: const Icon(Icons.forward_10),
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('video_back_once', value);
                    });
                  },
                  initialValue: sp.getBool('video_back_once') ?? false,
                  title: const Text('رجوع مباشر من ملء الشاشة'),
                  description: const Text('ضغطة واحدة تغلق الفيديو وتعيدك للمنشور'),
                  leading: const Icon(Icons.fullscreen_exit),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.upload_file),
                  title: const Text('تصدير الإعدادات'),
                  description: const Text('حفظ إعداداتك في ملف'),
                  onPressed: (context) => exportSettings(),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.settings_backup_restore),
                  title: const Text('استيراد الإعدادات'),
                  description: const Text('استعادة الإعدادات من ملف'),
                  onPressed: importSettings,
                ),
                SettingsTile.switchTile(
                  onToggle: (value) {
                    setState(() {
                      sp.setBool('weak_net_shown', value);
                      // A hidden mode must not stay on unnoticed.
                      if (!value) sp.setBool('weak_net', false);
                    });
                    ref.invalidate(fbWebViewProvider);
                  },
                  initialValue: sp.getBool('weak_net_shown') ?? false,
                  title: const Text('إظهار خيار الإنترنت الضعيف'),
                  leading: const Icon(Icons.visibility_outlined),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.person),
                  title: Text('custom_useragent'.tr()),
                  trailing: Visibility(
                    visible: sp.getBool(SpKeys.enabled(SpKeys.customUserAgent)) ?? false,
                    child: const Icon(Icons.check_circle),
                  ),
                  onPressed: (context) async {
                    final before = PrefController.getUserAgent();
                    await showTextInputDialog(
                      spKey: SpKeys.customUserAgent,
                      hint: PrefController.getUserAgent(),
                      //line breaks are cleaned out on save, so the stored
                      //value is one the webview accepts
                      clean: (text) => sanitizeUserAgent(text) ?? '',
                    );
                    setState(() {});
                    if (PrefController.getUserAgent() != before) {
                      showToast("rebooting".tr());
                      Restart.restartApp();
                    }
                  },
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.css),
                  title: Text('custom_js'.tr()),
                  trailing: Visibility(
                    visible:
                        sp.getBool(SpKeys.enabled(SpKeys.customJs)) ?? false,
                    child: const Icon(Icons.check_circle),
                  ),
                  onPressed: (context) async {
                    await showTextInputDialog(
                      spKey: SpKeys.customJs,
                      hint: CustomJs.exampleJs,
                    );
                    setState(() {});
                  },
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.javascript_sharp),
                  title: Text('custom_css'.tr()),
                  trailing: Visibility(
                    visible: sp.getBool(SpKeys.enabled(SpKeys.customCss)) ?? false,
                    child: const Icon(Icons.check_circle),
                  ),
                  onPressed: (context) async {
                    await showTextInputDialog(
                      spKey: SpKeys.customCss,
                      hint: '._5rgt._5msi { text-align: center;}',
                    );
                    setState(() {});
                  },
                ),
                if (isDev)
                  SettingsTile.navigation(
                    enabled: !sp.getString(SpKeys.customCss).isNullOrEmpty() ||
                        !sp.getString(SpKeys.customJs).isNullOrEmpty() ||
                        !sp.getString(SpKeys.customUserAgent).isNullOrEmpty(),
                    leading: const Icon(Icons.send_time_extension),
                    title: Text('send_to_dev'.tr()),
                    description: Text('send_to_dev_desc'.tr()),
                    onPressed: (context) => showSendCodeToDev(),
                  ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.private_connectivity_outlined),
                  title: Text('custom_proxy'.tr()),
                  trailing: Visibility(
                    visible: sp.getBool(SpKeys.enabled(SpKeys.customProxy)) ?? false,
                    child: const Icon(Icons.check_circle),
                  ),
                  onPressed: (context) async {
                    const spKey = SpKeys.customProxy;
                    final spKeyEnabled = SpKeys.enabled(spKey);
                    final spKeyIp = SpKeys.customProxyIp;
                    final spKeyPort = SpKeys.customProxyPort;

                    final ip = sp.getString(spKeyIp);
                    final port = sp.getString(spKeyPort);

                    await showProxyDialog();

                    final newIp = sp.getString(spKeyIp);
                    final newPort = sp.getString(spKeyPort);
                    final enabled = sp.getBool(spKeyEnabled) ?? false;

                    if ((ip != newIp || port != newPort) && enabled) {
                      Restart.restartApp();
                    }

                    setState(() {});
                  },
                ),
              ],
            ),
            'about': SettingsSection(
              title: Text('the_project'.tr().capitalize()),
              tiles: <SettingsTile>[
                SettingsTile.navigation(
                  leading: const Icon(Icons.privacy_tip),
                  title: Text('privacy'.tr().capitalize()),
                  description: Text("disclaimer_privacy".tr()),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.share),
                  title: Text('shareapp'.tr()),
                  onPressed: (BuildContext context) async {
                    Share.share(storeServices.appListingUrl);
                  },
                ),
                //the store's own rating sheet exists only where there is a
                //store; F-Droid has no ratings
                if (storeServices.canRequestReview)
                  SettingsTile.navigation(
                    leading: const Icon(Icons.star),
                    title: Text('review5stars_v1'.tr()),
                    onPressed: (BuildContext context) async {
                      await storeServices.requestReview();
                    },
                  ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.bug_report),
                  title: Text('report_issue'.tr()),
                  onPressed: (BuildContext context) =>
                      launchUrl(Uri.parse(kGithubIssuesUrl)),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.code),
                  title: const Text('GitHub'),
                  description: Text('source_code'.tr()),
                  onPressed: (BuildContext context) =>
                      launchInAppUrl(context, kGithubProjectUrl),
                ),
                SettingsTile.navigation(
                  leading: const Icon(Icons.perm_device_info),
                  title: Text('version'.tr().capitalize()),
                  description: Text(packageInfo.version),
                ),
              ],
            ),
            }),
            ],
          ),
        ),
      ),
    );
  }

  /// The sections in the order chosen on [SettingsOrderPage].
  List<Widget> _ordered(Map<String, SettingsSection> sections) => [
        for (final id in settingsOrder())
          SettingsCardSection(
            key: ValueKey('settings_$id'),
            title: kSettingsSections[id]!,
            color: kSectionColors[id]!,
            //open unless folded by the app bar button, flipped by a tap
            open: _collapsed == _toggled.contains(id),
            onToggle: () => setState(() {
              if (!_toggled.remove(id)) _toggled.add(id);
            }),
            tiles: sections[id]!.tiles.whereType<SettingsTile>().toList(),
          ),
      ];

  bool get _collapsed => sp.getBool('settings_collapsed') ?? true;

  Future<void> _chooseSortMethod(BuildContext context) async {
    final hold = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('طريقة الترتيب'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('زر الترتيب ثم السحب من المقبض'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('ضغط مطول على المجموعة ثم السحب'),
          ),
        ],
      ),
    );
    if (hold == null) return;
    await sp.setBool('links_reorder_hold', hold);
    if (mounted) setState(() {});
  }

  Future<bool> handlePermission(bool isTurningOn, Permission permission) async {
    final status = await permission.status;
    if (isTurningOn) {
      //going from off to on
      switch (status) {
        case PermissionStatus.restricted:
        case PermissionStatus.limited:
        case PermissionStatus.denied:
          //null when another request's dialog is still up; the status read
          //below is then simply what the OS already had
          await _permissionGate.run(permission.request);
          break;
        case PermissionStatus.provisional:
        case PermissionStatus.granted:
          break;
        case PermissionStatus.permanentlyDenied:
          await openAppSettings();
          break;
      }
    } else {
      //going from on to off
      switch (status) {
        case PermissionStatus.permanentlyDenied:
        case PermissionStatus.restricted:
        case PermissionStatus.limited:
        case PermissionStatus.denied:
          break;
        case PermissionStatus.granted:
        case PermissionStatus.provisional:
          await openAppSettings();
          debugPrint("revoke_permission".tr());
          break;
      }
    }
    return permission.status.isGranted;
  }

  Future<void> showTextInputDialog({
    required String spKey,
    String? hint,
    String Function(String text)? clean,
  }) async {
    final spKeyEnabled = SpKeys.enabled(spKey);

    final _textEditingController = TextEditingController();
    _textEditingController.text = sp.getString(spKey) ?? "";

    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          content: StatefulBuilder(
            builder: (context, StateSetter _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('enabled'.tr().capitalize()),
                    value: sp.getBool(spKeyEnabled) ?? false,
                    onChanged: (value) {
                      _setState(() {
                        sp.setBool(spKeyEnabled, value);
                      });
                      if (value) {
                        showToast("default value will be overwritten".tr());
                      }
                    },
                  ),
                  TextField(
                    minLines: 4,
                    maxLines: 10,
                    controller: _textEditingController,
                    decoration: InputDecoration(hintText: hint),
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('delete'.tr().capitalize()),
              onPressed: () {
                sp.remove(spKey);
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('cancel'.tr().capitalize()),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('save'.tr().capitalize()),
              onPressed: () {
                setState(() {
                  final text = _textEditingController.text;
                  sp.setString(spKey, clean?.call(text) ?? text.trim());
                });
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> showTextZoomDialog() async {
    var textZoom = PrefController.getTextZoom();

    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('text_zoom'.tr()),
          content: StatefulBuilder(
            builder: (context, StateSetter _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("$textZoom%"),
                  Slider(
                    value: textZoom.toDouble(),
                    min: kMinTextZoom.toDouble(),
                    max: kMaxTextZoom.toDouble(),
                    //one stop every 5%, finer than that is not noticeable
                    divisions: (kMaxTextZoom - kMinTextZoom) ~/ 5,
                    label: "$textZoom%",
                    onChanged: (value) =>
                        _setState(() => textZoom = value.round()),
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('reset'.tr().capitalize()),
              onPressed: () async {
                await PrefController.setTextZoom(kDefaultTextZoom);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('cancel'.tr().capitalize()),
              onPressed: () => Navigator.of(context).pop(),
            ),
            TextButton(
              child: Text('save'.tr().capitalize()),
              onPressed: () async {
                await PrefController.setTextZoom(textZoom);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void showSendCodeToDev() {
    var sendCss = true;
    var sendJs = true;
    var sendUserAgent = true;

    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          content: StatefulBuilder(
            builder: (context, StateSetter _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('send_useragent'.tr()),
                    value: sendUserAgent,
                    onChanged: (value) {
                      _setState(() => sendUserAgent = value);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('send_css'.tr()),
                    value: sendCss,
                    onChanged: (value) {
                      _setState(() => sendCss = value);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('send_js'.tr()),
                    value: sendJs,
                    onChanged: (value) {
                      _setState(() => sendJs = value);
                    },
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('cancel'.tr()),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('compose email'.tr()),
              onPressed: () {
                String myCss;
                String myJs;
                String myUserAgent;
                myCss = myJs = myUserAgent = "";

                if (sendCss) {
                  myCss = Uri.encodeFull(sp.getString(SpKeys.customCss) ?? "");
                }

                if (sendJs) {
                  myJs = Uri.encodeFull(sp.getString(SpKeys.customJs) ?? "");
                }

                if (sendUserAgent) {
                  myUserAgent =
                      Uri.encodeFull(sp.getString(SpKeys.customUserAgent) ?? "");
                }

                final link =
                    "mailto:$kDevEmail?subject=SlimSocial%3A%20new%20code%20suggestion&body=Hi%20Leo%2C%0A%0Athis%20code%20is%20good%20for%20these%20reasons%3A%0A-%20...%0A-%20...%0A%0AMy%20CSS%3A%20%0A$myCss%0A%0A-----%0A%0AMy%20js%3A%20%0A$myJs%0A%0A---%0A%0AMy%20user%20agent%3A%20%0A$myUserAgent%0A";

                launchUrl(Uri.parse(link));
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _updatePermissionsToggle() async {
    for (final entry in permissions.entries) {
      final permission = entry.value;
      final spKey = entry.key;

      final permissionValue = await permission.isGranted;
      if (!mounted) return;
      setState(() {
        sp.setBool(spKey, permissionValue);
      });
    }
  }

  Future<void> showProxyDialog() async {
    const spKey = SpKeys.customProxy;
    final spKeyEnabled = SpKeys.enabled(spKey);
    final spKeyIp = SpKeys.customProxyIp;
    final spKeyPort = SpKeys.customProxyPort;

    final _ipController = TextEditingController();
    _ipController.text = sp.getString(spKeyIp) ?? "";
    final _portController = TextEditingController();
    _portController.text = sp.getString(spKeyPort) ?? "";

    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          content: StatefulBuilder(
            builder: (context, StateSetter _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('enabled'.tr().capitalize()),
                    value: sp.getBool(spKeyEnabled) ?? false,
                    onChanged: (value) {
                      _setState(() {
                        sp.setBool(spKeyEnabled, value);
                      });
                      if (value) {
                        showToast("default value will be overwritten".tr());
                      }
                    },
                  ),
                  Row(
                    children: [
                      Flexible(
                        flex: 4,
                        child: TextField(
                          minLines: 1,
                          controller: _ipController,
                          decoration:
                              const InputDecoration(hintText: "localhost"),
                        ),
                      ),
                      const Text(" : "),
                      Flexible(
                        flex: 2,
                        child: TextField(
                          minLines: 1,
                          controller: _portController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(hintText: "8888"),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('delete'.tr().capitalize()),
              onPressed: () {
                sp.remove(spKey);
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('cancel'.tr().capitalize()),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('save'.tr().capitalize()),
              onPressed: () {
                final port = _portController.text.trim();
                final ip = _ipController.text.trim();

                if (port.isNullOrEmpty() || port.isNullOrEmpty()) {
                  Navigator.of(context).pop();
                  return;
                }

                setState(() {
                  sp.setString(spKeyPort, port);
                  sp.setString(spKeyIp, ip);
                });

                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }
}

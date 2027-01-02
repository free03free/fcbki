import 'package:slimsocial_for_facebook/screens/main_screen.dart';
import 'package:slimsocial_for_facebook/utils/kid_guard.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';
import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:slimsocial_for_facebook/screens/backgrounds_page.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:native_flutter_proxy/native_flutter_proxy.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/screens/public_links_page.dart';
import 'package:slimsocial_for_facebook/screens/settings_page.dart';
import 'package:slimsocial_for_facebook/services/store.dart';
import 'package:slimsocial_for_facebook/style/color_schemes.g.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';
import 'package:slimsocial_for_facebook/utils/telemetry.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:slimsocial_for_facebook/widgets/groups_auto_sync.dart';
import 'package:slimsocial_for_facebook/screens/groups_feed.dart';

late SharedPreferences sp;

final _navigator = GlobalKey<NavigatorState>();

Future<void> _openOverMain() async {
  while (_navigator.currentState == null) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  final navigator = _navigator.currentState!;
  navigator.popUntil((route) => route.isFirst);
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const HomePage()),
    ),
  );
}

/// A link from outside the app, opened under kid mode's limits. The screens
/// below are replaced, so back leads to the public links and not to the feed.
Future<void> _openKidLink(Uri uri) async {
  // On a cold start the link can arrive before the app is on screen.
  while (_navigator.currentState == null) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  final navigator = _navigator.currentState!;
  unawaited(
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => mainScreen()),
      (route) => false,
    ),
  );
  final safe = kidSafeUri(uri);
  if (safe == null) {
    showToast('هذا الرابط غير متاح في وضع الطفل');
    return;
  }
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => KidPage(url: safe.toString())),
    ),
  );
}

//riverpod state
final fbWebViewProvider =
    StateNotifierProvider<webViewUriState, Uri>(webViewUriState.new);
final messengerWebViewProvider =
    StateNotifierProvider<webViewUriState, Uri>(webViewUriState.new);

late PackageInfo packageInfo;

Future<void> main() async {
  //the binding has to exist before Sentry can talk to the platform channel,
  //and the rest of the startup runs inside the guarded runner so a failure
  //while loading translations or preferences is reported instead of lost
  WidgetsFlutterBinding.ensureInitialized();
  await Telemetry.init(_startApp);
}

Future<void> _startApp() async {
  await EasyLocalization.ensureInitialized();
  packageInfo = await PackageInfo.fromPlatform();
  sp = await SharedPreferences.getInstance();
  //counted here rather than in the home screen: this runs exactly once per
  //cold start, while the screen can be rebuilt without the app restarting
  await sp.setInt(SpKeys.ratingOpens, (sp.getInt(SpKeys.ratingOpens) ?? 0) + 1);
  //the saved supporter flag is only a cache: ask Play once per cold start,
  //without holding up the first frame for it
  unawaited(storeServices.restoreSupporter());
  final container = ProviderContainer();

  if (sp.getBool("custom_proxy_enabled") ?? false) _setupProxy();

  //library to handle app links (link that open the app)
  final _appLinks = AppLinks();

  // Subscribe to all events when app is started.
  _appLinks.uriLinkStream.listen((uri) {
    debugPrint("Received uri: $uri");
    //the posts as the main screen: no outside link opens another page
    if (PrefController.mainScreen() == 'groups' && groupsOpenAsPosts) {
      showToast('الروابط الخارجية مقفلة مع صفحة المنشورات');
      return;
    }
    if (((sp.getBool('kid_public_links') ?? false) ||
            (sp.getBool('kid_groups') ?? false)) &&
        !(sp.getBool('kid_mode') ?? false)) {
      unawaited(_openKidLink(uri));
      return;
    }
    //run the app with the uri
    container.read(fbWebViewProvider.notifier).updateUrl(uri.toString());
    // A list as the main screen shows no page, so the link gets its own.
    if (!(sp.getBool('kid_mode') ?? false) &&
        PrefController.mainScreen() != 'feed') {
      unawaited(_openOverMain());
    }
  });

  runApp(
    ProviderScope(
      parent: container,
      child: EasyLocalization(
        supportedLocales: const [
          Locale('it', 'IT'),
          Locale('en', 'US'),
          Locale('fr', 'FR'),
          Locale('es', 'ES'),
          Locale('de', 'DE'),
          Locale('pt', 'PT'),
          Locale('nl', 'NL'),
          Locale('ru', 'RU'),
          Locale('pl', 'PL'),
          Locale('tr', 'TR'),
          Locale('zh', 'CN'),
          Locale('ja', 'JP'),
          Locale('ko', 'KR'),
          Locale('ar', 'AR'),
          Locale('hi', 'IN'),
          Locale('sv', 'SE'),
          Locale('no', 'NO'),
          Locale('fi', 'FI'),
          Locale('da', 'DK'),
          Locale('cs', 'CZ'),
          Locale('sk', 'SK'),
          Locale('hu', 'HU'),
          Locale('ro', 'RO'),
          Locale('uk', 'UA'),
          Locale('bg', 'BG'),
          Locale('hr', 'HR'),
          Locale('sr', 'SP'),
          Locale('sl', 'SI'),
          Locale('et', 'EE'),
          Locale('lv', 'LV'),
          Locale('lt', 'LT'),
          Locale('he', 'IL'),
          Locale('fa', 'IR'),
          Locale('ur', 'PK'),
          Locale('bn', 'IN'),
          Locale('ta', 'IN'),
          Locale('te', 'IN'),
          Locale('mr', 'IN'),
          Locale('ml', 'IN'),
          Locale('th', 'TH'),
          Locale('vi', 'VN'),
          Locale('pt', 'BR'),
          Locale('zh', 'TW'),
          Locale('af', 'ZA'),
          Locale('ca', 'ES'),
          Locale('el', 'GR'),
          Locale('ha', 'NG'),
          Locale('ig', 'NG'),
          Locale('pcm', 'NG'),
          Locale('yo', 'NG'),
        ],
        path: 'assets/lang',
        fallbackLocale: const Locale('en', 'US'),
        // Without this the fallback file is never loaded, so a key missing from
        // the active locale renders as the raw key string instead of English.
        useFallbackTranslations: true,
        child: const SlimSocialApp(),
      ),
    ),
  );
}

void _setupProxy() {
  final ip = sp.getString("custom_proxy_ip");
  final port = sp.getString("custom_proxy_port");
  if (ip == null || port == null) {
    showToast("error_proxy".tr());
    return;
  }

  try {
    final proxy = CustomProxy(ipAddress: ip, port: int.parse(port));
    proxy.enable();
    showToast("proxy_is_active".tr());
  } catch (e) {
    showToast("error_proxy with {}:{}".tr(args: [ip, port]));
  }
}

class SlimSocialApp extends StatefulWidget {
  const SlimSocialApp({super.key});

  @override
  State<SlimSocialApp> createState() => _SlimSocialAppState();

  /// InheritedWidget style accessor to our State object.
  static _SlimSocialAppState of(BuildContext context) =>
      context.findAncestorStateOfType<_SlimSocialAppState>()!;
}

class _SlimSocialAppState extends State<SlimSocialApp> {
  _SlimSocialAppState() {
    _themeMode =
        CustomCss.darkThemeCss.isEnabled() ? ThemeMode.dark : ThemeMode.light;
  }
  late ThemeMode _themeMode;

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    //TODO change app title dynamically

    return MaterialApp(
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      title: 'Facebook group',
      //no textTheme: the platform default is Roboto, which is the font this
      //used to download from fonts.gstatic.com on every cold start — a
      //request that bought nothing and, when it failed, was reported as a
      //fatal error (SLIMSOCIAL-7)
      theme: ThemeData(
        useMaterial3: false,
        colorScheme: lightColorScheme,
        scaffoldBackgroundColor: background('bg_app'),
      ),
      darkTheme: ThemeData(
        useMaterial3: false,
        colorScheme: darkColorScheme,
      ),
      themeMode: _themeMode,
      // The "advanced interface" setting picks the cold-start screen: the
      // original feed, or a named list of public links first (#SLIMSOCIAL-UI).
      home: (sp.getBool('kid_mode') ?? false) ? const KidPage() : mainScreen(),
      navigatorObservers: [KidGuard()],
      //above every screen, so the lists can be read wherever the reader is
      builder: (context, child) =>
          GroupsAutoSync(key: GroupsAutoSync.host, child: child!),
      routes: {
        "/settings": (context) => const SettingsPage(),
      },
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
    );
  }

  void changeTheme(ThemeMode themeMode) {
    setState(() {
      _themeMode = themeMode;
    });
  }
}

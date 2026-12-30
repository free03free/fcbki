import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

/// While kid mode is on, removes any screen other than the kid feed and the
/// PIN prompt, however it was opened.
class KidGuard extends NavigatorObserver {
  static const _allowed = {'/', 'kid', 'pin'};

  void _check(Route<dynamic>? route) {
    if (route is! PageRoute || !(sp.getBool('kid_mode') ?? false)) return;
    if (_allowed.contains(route.settings.name)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) navigator?.removeRoute(route);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _check(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _check(newRoute);
}

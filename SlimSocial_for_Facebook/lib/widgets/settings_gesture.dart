import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/settings_lock_page.dart';

/// The top bar title as the only, unmarked way into Settings: a long press or
/// ten taps in a row, whichever one is chosen in Settings.
class SettingsGesture extends StatefulWidget {
  const SettingsGesture({
    required this.child,
    this.onTap,
    this.onClosed,
    super.key,
  });

  static const prefKey = 'settings_by_taps';

  final Widget child;
  final VoidCallback? onTap;

  /// Called after Settings is closed.
  final VoidCallback? onClosed;

  @override
  State<SettingsGesture> createState() => _SettingsGestureState();
}

class _SettingsGestureState extends State<SettingsGesture> {
  static const _needed = 10;

  /// A longer pause than this starts the count again.
  static const _maxGap = Duration(seconds: 1);

  int _taps = 0;
  DateTime _last = DateTime(0);

  Future<void> _open() async {
    if (!await unlockSettingsIfNeeded(context) || !mounted) return;
    await Navigator.of(context).pushNamed('/settings');
    if (!mounted) return;
    setState(() {});
    widget.onClosed?.call();
  }

  void _tap() {
    widget.onTap?.call();
    if (!(sp.getBool(SettingsGesture.prefKey) ?? true)) return;
    final now = DateTime.now();
    _taps = now.difference(_last) <= _maxGap ? _taps + 1 : 1;
    _last = now;
    if (_taps < _needed) return;
    _taps = 0;
    _open();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        onLongPress:
            (sp.getBool(SettingsGesture.prefKey) ?? true) ? null : _open,
        child: SizedBox(
          width: double.infinity,
          height: kToolbarHeight,
          child: Center(child: widget.child),
        ),
      );
}

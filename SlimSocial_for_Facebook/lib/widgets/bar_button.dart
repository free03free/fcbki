import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

/// 0 plain icons, 1 circle, 2 pill with a word, 3 orange pill with a word.
const kBarStyleKey = 'bar_btn_style';
const kBarColorKey = 'bar_btn_color';
const kBarAllKey = 'bar_btn_all';

/// The back button of videos has its own choice, plain until changed.
const kVideoBackStyleKey = 'video_back_style';
const kVideoBackColorKey = 'video_back_color';

/// Whether each of the two screens shows a back button. Both start on.
const kBackNormalKey = 'back_show_normal';
const kBackReaderKey = 'back_show_reader';
bool showBack(String key) => sp.getBool(key) ?? true;

/// A top bar button, shaped and coloured as chosen in the settings.
class BarButton extends StatelessWidget {
  const BarButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.isBack = false,
    this.isVideo = false,
    super.key,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  /// Icon colour of the plain style.
  final Color? color;
  final bool isBack;

  /// A back button shown over or beside a video.
  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    final video = isBack && isVideo;
    final style = sp.getInt(video ? kVideoBackStyleKey : kBarStyleKey) ?? 0;
    if (style == 0 || (!isBack && !(sp.getBool(kBarAllKey) ?? false))) {
      return IconButton(
        icon: icon,
        tooltip: tooltip,
        color: color,
        onPressed: onPressed,
      );
    }
    final chosen = sp.getInt(video ? kVideoBackColorKey : kBarColorKey);
    final fill = chosen != null
        ? Color(chosen)
        : (style == 3 ? const Color(0xFFF57C00) : Colors.white);
    final ink = fill == Colors.white
        ? const Color(0xFF355CA8)
        : ThemeData.estimateBrightnessForColor(fill) == Brightness.light
            ? Colors.black
            : Colors.white;
    // Only "back" carries a word: several worded buttons would not fit.
    if (isBack && style > 1) {
      return Center(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: ink,
            elevation: 3,
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: icon,
          label: const Text('رجوع'),
          onPressed: onPressed,
        ),
      );
    }
    return IconButton.filled(
      style: IconButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: ink,
      ),
      visualDensity: VisualDensity.compact,
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

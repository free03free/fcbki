import 'package:flutter/material.dart';
import 'package:settings_ui/settings_ui.dart';

/// Page colour behind the settings cards.
const kSettingsBackground = Color(0xFF0A0D14);

/// The accent of each settings section.
const kSectionColors = <String, Color>{
  'kid': Color(0xFF8AB4D8), //soft sky blue
  'links': Color(0xFF93C5A8), //sage
  'hide': Color(0xFFD9A5A0), //dusty rose
  'style': Color(0xFFD8BC8A), //sand
  'interface': Color(0xFF86C2C4), //calm teal
  'facebook': Color(0xFF9DAEDB), //periwinkle
  'permissions': Color(0xFFB4C494), //olive
  'advanced': Color(0xFFA9B6C2), //slate
  'about': Color(0xFFC2B5A5), //stone
};

/// A section name that folds and unfolds its cards.
///
/// The cards are drawn here, not by a nested [SettingsSection]: that list
/// inside an ExpansionTile read the tile's stored `bool` as its scroll offset
/// and crashed with "type 'bool' is not a subtype of type 'double?'".
class SettingsCardSection extends StatelessWidget {
  const SettingsCardSection({
    required this.title,
    required this.color,
    required this.open,
    required this.onToggle,
    required this.tiles,
    super.key,
  });

  final String title;
  final Color color;
  final bool open;
  final VoidCallback onToggle;
  final List<SettingsTile> tiles;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: color,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      color: color,
                    ),
                  ],
                ),
              ),
            ),
            if (open)
              for (final tile in tiles) _SettingsCard(tile: tile, color: color),
          ],
        ),
      );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.tile, required this.color});

  final SettingsTile tile;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isSwitch = tile.onToggle != null;
    final value = tile.initialValue ?? false;
    final VoidCallback? onTap = !tile.enabled
        ? null
        : isSwitch
            ? () => tile.onToggle!(!value)
            : tile.onPressed == null
                ? null
                : () => tile.onPressed!(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: tile.enabled ? 1 : 0.45,
        child: Material(
          color: Color.alphaBlend(
            color.withValues(alpha: 0.10),
            kSettingsBackground,
          ),
          shape: RoundedRectangleBorder(
            side: BorderSide(color: color, width: 1.2),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: color.withValues(alpha: 0.22),
                    child: IconTheme(
                      data: IconThemeData(color: color, size: 21),
                      child: tile.leading ?? const Icon(Icons.settings),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle.merge(
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          child: tile.title,
                        ),
                        if (tile.description != null)
                          DefaultTextStyle.merge(
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                            ),
                            child: tile.description!,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (tile.trailing != null)
                    DefaultTextStyle.merge(
                      style: TextStyle(color: color),
                      child: IconTheme(
                        data: IconThemeData(color: color),
                        child: tile.trailing!,
                      ),
                    ),
                  if (isSwitch)
                    Switch(
                      value: value,
                      //green when on, red when off
                      activeTrackColor: const Color(0xFF2E7D32),
                      inactiveTrackColor: const Color(0xFFC62828),
                      thumbColor: const WidgetStatePropertyAll(Colors.white),
                      trackOutlineColor:
                          const WidgetStatePropertyAll(Colors.transparent),
                      onChanged: tile.enabled ? tile.onToggle : null,
                    )
                  else if (tile.onPressed != null)
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: color.withValues(alpha: 0.22),
                      //mirrors itself in right-to-left
                      child: Icon(Icons.chevron_right, color: color, size: 20),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

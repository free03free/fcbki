import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';

const _key = 'settings_order';

/// The settings sections in their original order.
const kSettingsSections = {
  'kid': 'وضع الطفل والحماية',
  'links': 'مجموعاتي والروابط',
  'hide': 'الإخفاء والحظر',
  'style': 'المظهر والخلفيات',
  'interface': 'الواجهة والدخول',
  'facebook': 'فيسبوك والتصفح',
  'permissions': 'الأذونات',
  'advanced': 'متقدم',
  'about': 'المشروع',
};

/// The reader's order. A section missing from it goes to the end.
List<String> settingsOrder() {
  final saved = sp.getStringList(_key) ?? [];
  return [
    ...saved.where(kSettingsSections.containsKey),
    ...kSettingsSections.keys.where((id) => !saved.contains(id)),
  ];
}

class SettingsOrderPage extends StatefulWidget {
  const SettingsOrderPage({super.key});

  @override
  State<SettingsOrderPage> createState() => _SettingsOrderPageState();
}

class _SettingsOrderPageState extends State<SettingsOrderPage> {
  var _order = settingsOrder();

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('ترتيب الأقسام'),
            actions: [
              IconButton(
                tooltip: 'الترتيب الأصلي',
                icon: const Icon(Icons.restore),
                onPressed: () async {
                  await sp.remove(_key);
                  if (mounted) setState(() => _order = settingsOrder());
                },
              ),
            ],
          ),
          body: ReorderableListView(
            header: const ListTile(
              subtitle: Text('اضغط مطولاً على القسم واسحبه إلى مكانه.'),
            ),
            onReorder: (from, to) {
              setState(() {
                final id = _order.removeAt(from);
                _order.insert(to > from ? to - 1 : to, id);
              });
              sp.setStringList(_key, _order);
            },
            children: [
              for (final id in _order)
                ListTile(
                  key: ValueKey(id),
                  title: Text(kSettingsSections[id]!),
                  trailing: const Icon(Icons.drag_handle),
                ),
            ],
          ),
        ),
      );
}

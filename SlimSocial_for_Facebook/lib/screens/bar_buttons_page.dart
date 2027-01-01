import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/widgets/bar_button.dart';

const _styles = [
  'العادي (كما كان)',
  'الشكل 1: دائرة',
  'الشكل 2: زر مع كلمة «رجوع»',
  'الشكل 3: زر برتقالي مع كلمة «رجوع»',
];

const _colors = [
  Colors.white,
  Color(0xFFF57C00),
  Color(0xFFD32F2F),
  Color(0xFF2E7D32),
  Color(0xFF6A1B9A),
  Color(0xFFFFD600),
  Colors.black,
];

class BarButtonsPage extends StatefulWidget {
  const BarButtonsPage({super.key});

  @override
  State<BarButtonsPage> createState() => _BarButtonsPageState();
}

class _BarButtonsPageState extends State<BarButtonsPage> {
  Future<void> _save(Future<bool> change) async {
    await change;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final style = sp.getInt(kBarStyleKey) ?? 0;
    final color = sp.getInt(kBarColorKey);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('أزرار الشريط العلوي')),
        body: ListView(
          children: [
            // How the back button will look.
            Container(
              color: const Color(0xFF355CA8),
              height: 64,
              alignment: Alignment.center,
              child: BarButton(
                icon: const Icon(Icons.arrow_back),
                color: Colors.white,
                isBack: true,
                onPressed: () {},
              ),
            ),
            for (var i = 0; i < _styles.length; i++)
              RadioListTile<int>(
                title: Text(_styles[i]),
                value: i,
                groupValue: style,
                onChanged: (v) => _save(sp.setInt(kBarStyleKey, v!)),
              ),
            SwitchListTile(
              title: const Text('تطبيق الشكل على باقي الأزرار'),
              subtitle: const Text('تظهر دوائر بنفس اللون'),
              value: sp.getBool(kBarAllKey) ?? false,
              onChanged: style == 0
                  ? null
                  : (v) => _save(sp.setBool(kBarAllKey, v)),
            ),
            const ListTile(title: Text('لون الزر')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final c in _colors)
                    GestureDetector(
                      onTap: () => _save(sp.setInt(kBarColorKey, c.value)),
                      child: CircleAvatar(
                        backgroundColor: Colors.grey,
                        radius: 22,
                        child: CircleAvatar(
                          backgroundColor: c,
                          radius: 20,
                          child: color == c.value
                              ? const Icon(Icons.check, color: Colors.grey)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _save(sp.remove(kBarColorKey)),
              child: const Text('اللون الافتراضي للشكل'),
            ),
          ],
        ),
      ),
    );
  }
}

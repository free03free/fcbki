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

  /// Preview, shape and colour of one place.
  Widget _section(BackCase place) {
    final color = sp.getInt(place.colorKey);
    return ExpansionTile(
      key: PageStorageKey(place.name),
      title: Text(place.label),
      subtitle: Text(_styles[place.style]),
      children: [
        Container(
          color: place == BackCase.full
              ? Colors.black
              : const Color(0xFF355CA8),
          height: 64,
          alignment: Alignment.center,
          child: BarButton(
            icon: const Icon(Icons.arrow_back),
            color: Colors.white,
            isBack: true,
            backCase: place,
            onPressed: () {},
          ),
        ),
        for (var i = 0; i < _styles.length; i++)
          RadioListTile<int>(
            title: Text(_styles[i]),
            value: i,
            groupValue: place.style,
            onChanged: (v) => _save(sp.setInt(place.styleKey, v!)),
          ),
        const ListTile(title: Text('لون الزر')),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in _colors)
              GestureDetector(
                onTap: () => _save(sp.setInt(place.colorKey, c.value)),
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
        TextButton(
          onPressed: () => _save(sp.remove(place.colorKey)),
          child: const Text('اللون الافتراضي للشكل'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('أزرار الشريط العلوي')),
        body: ListView(
          children: [
            SwitchListTile(
              title: const Text('زر الرجوع في التصفح العادي'),
              value: showBack(kBackNormalKey),
              onChanged: (v) => _save(sp.setBool(kBackNormalKey, v)),
            ),
            SwitchListTile(
              title: const Text('زر الرجوع في شاشة القراءة'),
              subtitle: const Text('زر رجوع الهاتف يبقى يعمل'),
              value: showBack(kBackReaderKey),
              onChanged: (v) => _save(sp.setBool(kBackReaderKey, v)),
            ),
            const Divider(),
            const ListTile(
              title: Text('شكل زر الرجوع في كل حالة'),
              subtitle: Text('اضغط على الحالة لاختيار شكلها ولونها'),
            ),
            for (final place in BackCase.values) _section(place),
            SwitchListTile(
              title: const Text('تطبيق الشكل العام على باقي الأزرار'),
              subtitle: const Text('تظهر دوائر بنفس اللون'),
              value: sp.getBool(kBarAllKey) ?? false,
              onChanged: BackCase.general.style == 0
                  ? null
                  : (v) => _save(sp.setBool(kBarAllKey, v)),
            ),
          ],
        ),
      ),
    );
  }
}

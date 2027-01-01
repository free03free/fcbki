import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:restart_app/restart_app.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';

const _marker = 'slimsocial_settings';

/// Never exported or replaced: they belong to this phone or this install.
bool _isLocal(String key) => const {
      // The settings lock, so a file can neither reveal nor remove it.
      SpKeys.settingsPinHash,
      SpKeys.settingsPinSalt,
      SpKeys.settingsLockType,
      // Permissions granted on this phone.
      SpKeys.gpsPermission,
      SpKeys.cameraPermission,
      SpKeys.photosPermission,
      // Purchases, counters and the last page visited.
      SpKeys.supporterActive,
      SpKeys.adsBlockedTotal,
      SpKeys.ratingOpens,
      SpKeys.ratingAsks,
      SpKeys.ratingAnswered,
      SpKeys.ratingLastAskedOpen,
      SpKeys.lastFeedUrl,
      SpKeys.lastFeedUserAgent,
    }.contains(key);

/// Saves the settings to a file in a place the reader chooses.
Future<void> exportSettings() async {
  try {
    final values = <String, Object?>{
      for (final key in sp.getKeys())
        if (!_isLocal(key)) key: sp.get(key),
    };
    final bytes = utf8.encode(jsonEncode({_marker: 1, 'values': values}));
    final date = DateTime.now().toIso8601String().substring(0, 10);
    final path = await FilePicker.platform.saveFile(
      fileName: 'slimsocial-settings-$date.json',
      bytes: bytes,
    );
    if (path != null) showToast('تم تصدير الإعدادات');
  } on Object catch (e) {
    debugPrint('settings export: $e');
    showToast('تعذّر تصدير الإعدادات');
  }
}

/// The settings held in a file; throws when it is not an exported one.
Map<String, Object> _decode(List<int> bytes) {
  final json = jsonDecode(utf8.decode(bytes));
  if (json is! Map || json[_marker] != 1) throw const FormatException();
  final values = <String, Object>{};
  for (final entry in (json['values'] as Map).entries) {
    final key = entry.key as String;
    final Object value = switch (entry.value) {
      final bool v => v,
      final int v => v,
      final double v => v,
      final String v => v,
      final List<dynamic> v => List<String>.from(v),
      _ => throw const FormatException(),
    };
    if (!_isLocal(key)) values[key] = value;
  }
  return values;
}

/// Replaces the settings with those of a chosen file, then restarts.
Future<void> importSettings(BuildContext context) async {
  try {
    final result = await FilePicker.platform.pickFiles(withData: true);
    final bytes = (result?.files.isEmpty ?? true) ? null : result!.files.first.bytes;
    if (bytes == null) return;
    // The whole file is read before anything is changed.
    final values = _decode(bytes);
    if (!context.mounted) return;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('استيراد الإعدادات'),
        content: const Text(
          'ستحل إعدادات الملف محل إعداداتك الحالية، ثم يُعاد تشغيل التطبيق. '
          'لا تستورد إلا ملفًا تثق بمصدره.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('استيراد'),
          ),
        ],
      ),
    );
    if (agreed != true) return;
    for (final key in sp.getKeys().toList()) {
      if (!_isLocal(key)) await sp.remove(key);
    }
    for (final MapEntry(:key, :value) in values.entries) {
      switch (value) {
        case final bool v:
          await sp.setBool(key, v);
        case final int v:
          await sp.setInt(key, v);
        case final double v:
          await sp.setDouble(key, v);
        case final String v:
          await sp.setString(key, v);
        case final List<String> v:
          await sp.setStringList(key, v);
      }
    }
    await Restart.restartApp();
  } on Object catch (e) {
    debugPrint('settings import: $e');
    showToast('تعذّر الاستيراد: الملف غير صالح');
  }
}

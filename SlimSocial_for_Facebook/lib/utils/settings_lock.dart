import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/main.dart';

/// How the settings lock is opened.
enum LockType { pin, pattern }

/// Guards the settings screen behind a PIN or a drawn pattern, so a child or anyone else who
/// picks up the phone can use the app but cannot turn off ad hiding, change
/// what loads at startup, or remove this lock itself.
///
/// This is a tamper lock for a shared device, not a secrets vault: the PIN
/// is 4 to 8 digits and is hashed, never stored or compared as plain text,
/// but nothing here resists someone willing to clear the app's storage.
/// Clearing data or reinstalling the app removes the lock along with every
/// other setting, by design — there is deliberately no recovery path that
/// would also let a stranger talk their way past a forgotten PIN.
class SettingsLock {
  const SettingsLock._();

  static const int minLength = 4;
  static const int maxLength = 8;

  /// The fewest dots a pattern may join.
  static const int minPatternDots = 4;

  /// Whether the settings screen is currently locked, by either method.
  static bool isEnabled() =>
      (sp.getString(SpKeys.settingsPinHash) ?? '').isNotEmpty;

  /// The method the lock was last set with. A lock saved before patterns
  /// existed has no stored type and is a PIN.
  static LockType get type =>
      sp.getString(SpKeys.settingsLockType) == LockType.pattern.name
          ? LockType.pattern
          : LockType.pin;

  /// Sets or replaces the PIN. [pin] must be [minLength] to [maxLength]
  /// digits; callers validate before calling this.
  static Future<void> setPin(String pin) => _save(pin, LockType.pin);

  /// Sets or replaces the lock with a pattern, given as the indices (0 to 8,
  /// row by row) of the dots in the order they were joined.
  static Future<void> setPattern(String pattern) =>
      _save(pattern, LockType.pattern);

  static Future<void> _save(String code, LockType type) async {
    final salt = _randomSalt();
    await sp.setString(SpKeys.settingsPinSalt, salt);
    await sp.setString(SpKeys.settingsPinHash, _hash(code, salt));
    await sp.setString(SpKeys.settingsLockType, type.name);
  }

  /// Removes the lock entirely. Callers verify the current PIN first.
  static Future<void> clearPin() async {
    await sp.remove(SpKeys.settingsPinHash);
    await sp.remove(SpKeys.settingsPinSalt);
    await sp.remove(SpKeys.settingsLockType);
  }

  /// Whether [pin] (digits, or a pattern's dot indices) matches the one last
  /// set with [setPin] or [setPattern].
  static bool verify(String pin) {
    final storedHash = sp.getString(SpKeys.settingsPinHash);
    final salt = sp.getString(SpKeys.settingsPinSalt);
    if (storedHash == null || salt == null) return false;
    return _hash(pin, salt) == storedHash;
  }

  static bool isValidPin(String pin) =>
      RegExp('^[0-9]{$minLength,$maxLength}\$').hasMatch(pin);

  static String _hash(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static String _randomSalt() {
    final rnd = Random.secure();
    return List.generate(16, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

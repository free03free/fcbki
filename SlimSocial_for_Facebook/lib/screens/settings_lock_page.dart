import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/utils/settings_lock.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:slimsocial_for_facebook/widgets/pattern_pad.dart';

/// Asks for the settings PIN or pattern and pops `true` once it is entered correctly.
/// Pops `false` (or nothing, on back) if the reader gives up.
class SettingsLockPage extends StatefulWidget {
  const SettingsLockPage({super.key});

  @override
  State<SettingsLockPage> createState() => _SettingsLockPageState();
}

class _SettingsLockPageState extends State<SettingsLockPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _wrongOnce = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    if (SettingsLock.verify(_controller.text.trim())) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _wrongOnce = true);
    _controller.clear();
    _focusNode.requestFocus();
  }

  void _submitPattern(String pattern) {
    if (SettingsLock.verify(pattern)) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _wrongOnce = true);
  }

  @override
  Widget build(BuildContext context) {
    final usesPattern = SettingsLock.type == LockType.pattern;
    return Scaffold(
      appBar: AppBar(title: Text('settings_locked'.tr().capitalize())),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 16),
              Text(
                (usesPattern ? 'enter_settings_pattern' : 'enter_settings_pin')
                    .tr(),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (usesPattern) ...[
                PatternPad(onCompleted: _submitPattern),
                if (_wrongOnce)
                  Text(
                    'wrong_pattern'.tr(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ] else ...[
                TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: true,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: SettingsLock.maxLength,
                  style: const TextStyle(fontSize: 24, letterSpacing: 8),
                  decoration: InputDecoration(
                    counterText: '',
                    errorText: _wrongOnce ? 'wrong_pin'.tr() : null,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _submit,
                  child: Text('unlock'.tr().capitalize()),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the lock gate if the settings screen is locked, and returns whether
/// the caller may proceed: `true` when there is no lock set, or the reader
/// entered it correctly; `false` if they backed out instead.
Future<bool> unlockSettingsIfNeeded(BuildContext context) async {
  if (!SettingsLock.isEnabled()) return true;
  final unlocked = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      settings: const RouteSettings(name: 'pin'),
      builder: (context) => const SettingsLockPage()),
  );
  return unlocked ?? false;
}

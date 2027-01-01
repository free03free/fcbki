import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Closes the app at once, from whichever screen is showing.
class ExitButton extends StatelessWidget {
  const ExitButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton.filled(
        tooltip: 'خروج من التطبيق',
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xFFD32F2F),
          foregroundColor: Colors.white,
        ),
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.power_settings_new),
        onPressed: SystemNavigator.pop,
      );
}

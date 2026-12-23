import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../services/app_clock.dart';
import '../services/native_bridge.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';

/// Covers the app while the phone's clock differs from the trusted time, since
/// schedules would look finished and could then be changed freely.
class ClockGuard extends StatelessWidget {
  final Widget child;
  const ClockGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<LanguageProvider>().translate;
    return ValueListenableBuilder(
      valueListenable: AppClock.isTampered,
      child: child,
      builder: (context, isTampered, child) => Stack(
        children: [
          ExcludeSemantics(excluding: isTampered, child: child),
          if (isTampered)
            Positioned.fill(
              child: Material(
                color: AppColors.paper,
                child: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const IconTile(AppIcons.clock, size: 72),
                          const SizedBox(height: 24),
                          Text(t('clock_title'), style: AppText.section, textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(t('clock_desc'), style: AppText.body, textAlign: TextAlign.center),
                          const SizedBox(height: 32),
                          AppButton(label: t('clock_settings'), large: true, onPressed: NativeBridge.openDateSettings),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

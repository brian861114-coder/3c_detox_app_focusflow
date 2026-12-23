import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// iOS button styles: one filled action per screen, the rest tinted or gray.
enum ButtonTone {
  primary(AppColors.blue, AppColors.surface),
  danger(Color(0xFFFFE2E0), AppColors.redText),
  plain(AppColors.fill, AppColors.ink);

  final Color fill;
  final Color label;
  const ButtonTone(this.fill, this.label);
}

class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final ButtonTone tone;
  final bool large;

  /// Null disables the button.
  final VoidCallback? onPressed;

  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.tone = ButtonTone.primary,
    this.large = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      backgroundColor: tone.fill,
      foregroundColor: tone.label,
      disabledBackgroundColor: AppColors.fill,
      disabledForegroundColor: AppColors.hint,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(large ? 16 : 12)),
      minimumSize: Size(large ? double.infinity : 64, large ? 58 : 46),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      textStyle: Theme.of(context).textTheme.bodyLarge!.copyWith(
            fontSize: large ? 20 : 18,
            fontWeight: FontWeight.w600,
          ),
    );
    final text = Text(label, textAlign: TextAlign.center);
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: text)
        : FilledButton.icon(style: style, onPressed: onPressed, icon: Icon(icon, size: 20), label: text);
  }
}

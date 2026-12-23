import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';

/// Bottom sheet with a wheel picker. Returns whether it was confirmed.
Future<bool> showWheelSheet(BuildContext context, {required String title, required Widget picker}) async {
  final t = context.read<LanguageProvider>().translate;
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    // The wheel needs vertical drags for itself.
    enableDrag: false,
    showDragHandle: false,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: AppText.section),
            SizedBox(height: 210, child: picker),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(sheet)),
                ),
                const SizedBox(width: 12),
                Expanded(child: AppButton(label: t('confirm'), onPressed: () => Navigator.pop(sheet, true))),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return confirmed ?? false;
}

/// Picks a duration below 24 hours, or null when cancelled.
Future<Duration?> pickDuration(
  BuildContext context, {
  required String title,
  required Duration initial,
  CupertinoTimerPickerMode mode = CupertinoTimerPickerMode.hm,
}) async {
  const longest = Duration(hours: 23, minutes: 59, seconds: 59);
  var picked = initial > longest ? longest : initial;
  final confirmed = await showWheelSheet(
    context,
    title: title,
    picker: CupertinoTimerPicker(
      mode: mode,
      initialTimerDuration: picked,
      onTimerDurationChanged: (value) => picked = value,
    ),
  );
  return confirmed ? picked : null;
}

Future<TimeOfDay?> pickTime(BuildContext context, {required String title, required TimeOfDay initial}) async {
  var picked = initial;
  final confirmed = await showWheelSheet(
    context,
    title: title,
    picker: CupertinoDatePicker(
      mode: CupertinoDatePickerMode.time,
      use24hFormat: true,
      initialDateTime: DateTime(2000, 1, 1, initial.hour, initial.minute),
      onDateTimeChanged: (value) => picked = TimeOfDay.fromDateTime(value),
    ),
  );
  return confirmed ? picked : null;
}

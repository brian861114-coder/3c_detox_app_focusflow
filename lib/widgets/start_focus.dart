import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/lock_mode.dart';
import '../providers/focus_provider.dart';
import '../providers/language_provider.dart';
import '../services/app_clock.dart';
import 'app_button.dart';
import 'unlock.dart';

/// Starts a session with the current settings; [wholePhone] overrides the scope
/// for this one. Locking the whole phone with no way out asks first.
Future<void> startFocus(BuildContext context, {bool? wholePhone}) async {
  final focus = context.read<FocusProvider>();
  if (focus.isSessionActive) return;
  final isWholePhone = wholePhone ?? focus.isWholePhone;
  if (isWholePhone && focus.lockMode == LockMode.strict) {
    final t = context.read<LanguageProvider>().translate;
    final end = TimeOfDay.fromDateTime(AppClock.now().add(Duration(seconds: focus.focusSeconds)));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('confirm_phone_title')),
        content: Text(t('confirm_phone_desc', arguments: {'time': end.format24()})),
        actions: [
          AppButton(label: t('cancel'), tone: ButtonTone.plain, onPressed: () => Navigator.pop(context, false)),
          AppButton(label: t('start_focus'), onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (confirmed != true || focus.isSessionActive) return;
  }
  focus.startFocus(isWholePhone: isWholePhone);
}

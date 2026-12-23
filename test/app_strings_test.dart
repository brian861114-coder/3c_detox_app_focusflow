import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_flow/l10n/app_strings.dart';

void main() {
  test('every language defines the same keys', () {
    final expected = appStrings['en']!.keys.toSet();
    for (final entry in appStrings.entries) {
      expect(entry.value.keys.toSet(), expected, reason: entry.key);
    }
  });

  test('every literal key used in the UI exists', () {
    final call = RegExp(r"\bt\('(\w+)'");
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      for (final match in call.allMatches(file.readAsStringSync())) {
        expect(appStrings['en'], contains(match[1]), reason: file.path);
      }
    }
  });
}

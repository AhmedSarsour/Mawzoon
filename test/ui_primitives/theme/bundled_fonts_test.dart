import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

/// The app must never depend on fetching fonts at runtime: a first launch
/// offline would fall back to the system font. Every family and weight the
/// default theme asks for has to be a file declared in pubspec.yaml.
void main() {
  final String pubspec = File('pubspec.yaml').readAsStringSync();

  Set<(String, int)> declared() {
    final Set<(String, int)> out = <(String, int)>{};
    String? family;
    String? asset;
    for (final String line in pubspec.split('\n')) {
      final RegExpMatch? f = RegExp(r'- family: (.+)$').firstMatch(line);
      if (f != null) family = f.group(1)!.trim();
      final RegExpMatch? a = RegExp(r'- asset: (assets/fonts/\S+)').firstMatch(line);
      if (a != null) asset = a.group(1);
      final RegExpMatch? w = RegExp(r'weight: (\d+)').firstMatch(line);
      if (w != null && family != null && asset != null) {
        expect(File(asset).existsSync(), isTrue, reason: '$asset is missing');
        out.add((family, int.parse(w.group(1)!)));
      }
    }
    return out;
  }

  for (final AppLanguage language in AppLanguage.values) {
    test('every ${language.code} text style uses a bundled family and weight',
        () {
      final Set<(String, int)> have = declared();
      final MawzoonTypography type = MawzoonTypography.forLanguage(language);
      final List<TextStyle> styles = <TextStyle>[
        type.wordmark, type.display, type.sectionTitle, type.dishName,
        type.dishDescription, type.body, type.macroFigure, type.macroUnit,
        type.capsuleLabel, type.buttonLabel, type.tagLabel, type.eyebrow,
        type.caption,
      ];
      for (final TextStyle s in styles) {
        final String family = s.fontFamily!;
        final int weight = (s.fontWeight ?? FontWeight.w400).value;
        expect(
          have.contains((family, weight)),
          isTrue,
          reason: '$family $weight is used but not bundled',
        );
      }
    });
  }
}

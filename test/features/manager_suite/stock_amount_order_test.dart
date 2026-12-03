import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/measure/quantity.dart';
import 'package:mawzoon/features/manager_suite/application/manager_suite_controller.dart';
import 'package:mawzoon/features/manager_suite/domain/inventory_ledger.dart';
import 'package:mawzoon/features/manager_suite/domain/raw_ingredient.dart';
import 'package:mawzoon/features/manager_suite/domain/stock_entry.dart';
import 'package:mawzoon/features/manager_suite/presentation/inventory_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/quantity_text.dart';
import 'package:mawzoon/features/manager_suite/presentation/recipe_calibrator_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/stock_count_screen.dart';
import 'package:mawzoon/features/manager_suite/presentation/stock_movement_dialog.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

const BundledMawzoonFonts _fonts = BundledMawzoonFonts();

/// The same letters can be drawn in the wrong order, so these tests ask where
/// each piece lands, not what the string says.
Rect _box(List<TextBox> boxes) => boxes
    .map((TextBox b) => b.toRect())
    .reduce((Rect a, Rect b) => a.expandToInclude(b));

Rect _span(WidgetTester t, Finder amount, String needle) {
  final RenderParagraph p = t.renderObject<RenderParagraph>(
    find.descendant(of: amount, matching: find.byType(RichText)),
  );
  final int at = p.text.toPlainText(includeSemanticsLabels: false).indexOf(
        needle,
      );
  expect(at, isNonNegative, reason: '"$needle" is not in this amount');
  return _box(
    p.getBoxesForSelection(
      TextSelection(baseOffset: at, extentOffset: at + needle.length),
    ),
  );
}

/// Number first when read right-to-left, minus on its left, all on one line.
void _expectArabicOrder(WidgetTester t, Finder amount) {
  final Quantity q = t.widget<QuantityText>(amount).quantity;
  final List<String> parts = q.format(AppLanguage.arabic).split(' ');
  final bool negative = parts.first.startsWith('-');
  final String digits = negative ? parts.first.substring(1) : parts.first;
  final Rect number = _span(t, amount, digits);
  final Rect unit = _span(t, amount, parts.last);
  expect(number.left, greaterThan(unit.right - 0.5), reason: q.toString());
  expect(number.center.dy, closeTo(unit.center.dy, 3), reason: 'one line');
  if (negative) {
    final Rect minus = _span(t, amount, '-');
    expect(minus.right, lessThan(number.left + 0.5), reason: 'minus on left');
    expect(minus.left, greaterThan(unit.right - 0.5));
  }
}

Future<ManagerSuiteController> _pump(
  WidgetTester t,
  Widget Function(ManagerSuiteController suite) home, {
  AppLanguage language = AppLanguage.arabic,
  Size size = const Size(1280, 900),
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  final ManagerSuiteController suite = ManagerSuiteController(
    ledger: InventoryLedger(),
  );
  addTearDown(suite.dispose);
  suite.setCount(RawStore.chickenBreast, Quantity.kilograms(12.4));
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(language: language, fonts: _fonts),
      locale: Locale(language.code),
      supportedLocales: mawzoonSupportedLocales,
      localizationsDelegates: mawzoonLocalizationsDelegates,
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(body: home(suite)),
    ),
  );
  await t.pump(const Duration(milliseconds: 300));
  return suite;
}

Widget _dialog(ManagerSuiteController suite) => StockMovementDialog(
      controller: suite,
      ingredient: RawStore.chickenBreast,
      initial: StockMovement.writeOff,
    );

final Finder _amounts = find.byType(QuantityText);

/// The bundled fonts, so "does it fit" is asked at real glyph widths.
Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final FontLoader loader = FontLoader(family);
    final Uint8List bytes = File('assets/fonts/$file').readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  for (final String weight in <String>['Regular', 'Medium', 'Bold']) {
    await load('IBM Plex Sans Arabic', 'IBMPlexSansArabic-$weight.ttf');
    await load('Plus Jakarta Sans', 'PlusJakartaSans-$weight.ttf');
  }
  // Stands in for the system fallback that draws Arabic in a Latin style.
  await load('Arial', 'IBMPlexSansArabic-Regular.ttf');
}

void main() {
  setUpAll(_loadFonts);

  for (final (String name, Widget Function(ManagerSuiteController) screen)
      in <(String, Widget Function(ManagerSuiteController))>[
    ('inventory', (ManagerSuiteController s) => InventoryScreen(controller: s)),
    ('count', (ManagerSuiteController s) => StockCountScreen(controller: s)),
    (
      'recipes',
      (ManagerSuiteController s) => RecipeCalibratorScreen(controller: s),
    ),
  ]) {
    testWidgets('$name: amounts read number then unit', (WidgetTester t) async {
      await _pump(t, screen);
      expect(_amounts, findsWidgets);
      for (int i = 0; i < _amounts.evaluate().length; i++) {
        _expectArabicOrder(t, _amounts.at(i));
      }
    });
  }

  // The server's book may go below zero (a shortfall); the preview can't.
  Future<void> short(WidgetTester t, {Size? size, double scale = 1}) async {
    final ManagerSuiteController suite = await _pump(
      t,
      (ManagerSuiteController s) {
        s.setCount(
          RawStore.chickenBreast,
          Quantity.fromMinorUnits(-600000, MeasureUnit.gram),
        );
        return StockMovementDialog(
          controller: s,
          ingredient: RawStore.chickenBreast,
        );
      },
      size: size ?? const Size(1280, 900),
      scale: scale,
    );
    await t.enterText(find.byType(TextField), '0.1');
    await t.pump();
    expect(suite.ledger.onHand(RawStore.chickenBreast).minorUnits, isNegative);
  }

  testWidgets('dialog: below zero keeps the minus on the left, old before new',
      (WidgetTester t) async {
    await short(t);
    // On the book, before, after.
    expect(_amounts, findsNWidgets(3));
    for (int i = 0; i < 3; i++) {
      expect(t.widget<QuantityText>(_amounts.at(i)).quantity.minorUnits,
          isNegative,);
      _expectArabicOrder(t, _amounts.at(i));
    }
    expect(
      t.getCenter(_amounts.at(1)).dx,
      greaterThan(t.getCenter(_amounts.at(2)).dx),
    );
  });

  testWidgets('narrow phone, double text: dialog fits', (WidgetTester t) async {
    await short(t, size: const Size(390, 844), scale: 2);
    expect(t.takeException(), isNull);
    for (int i = 0; i < 3; i++) {
      _expectArabicOrder(t, _amounts.at(i));
    }
  });

  testWidgets('narrow phone, double text: count fits', (WidgetTester t) async {
    await _pump(
      t,
      (ManagerSuiteController s) => StockCountScreen(controller: s),
      size: const Size(390, 844),
      scale: 2,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('English amounts are untouched', (WidgetTester t) async {
    await _pump(t, _dialog, language: AppLanguage.english);
    expect(find.text('12.40 kg'), findsWidgets);
  });

  for (final AppLanguage language in AppLanguage.values) {
    testWidgets('typing box, ${language.name}: unit side, sign, trailing dot',
        (WidgetTester t) async {
      await _pump(t, _dialog, language: language);
      await t.enterText(find.byType(TextField), '12.');
      await t.pump();
      final RenderEditable field =
          t.state<EditableTextState>(find.byType(EditableText)).renderEditable;
      Rect typed(int from, int to) => _box(
            field.getBoxesForSelection(
              TextSelection(baseOffset: from, extentOffset: to),
            ),
          ).shift(field.localToGlobal(Offset.zero));
      final Rect digits = typed(0, 2);
      expect(
        typed(2, 3).left,
        greaterThan(digits.right - 0.5),
        reason: 'the dot stays after the digits',
      );
      final double unit = t
          .getCenter(
            find.descendant(
              of: find.byType(TextField),
              matching: find.text(MeasureUnit.gram.bulk.resolve(language)),
            ),
          )
          .dx;
      final double sign = t
          .getCenter(
            find.descendant(
              of: find.byType(TextField),
              matching: find.text('−'),
            ),
          )
          .dx;
      if (language == AppLanguage.arabic) {
        expect(unit, lessThan(sign));
        expect(sign, lessThan(digits.left));
        expect(
          t.getRect(find.byType(TextField)).right - typed(0, 3).right,
          lessThan(24),
          reason: 'the number sits against the right edge',
        );
      } else {
        expect(sign, lessThan(digits.left));
        expect(unit, greaterThan(typed(0, 3).right));
      }
    });
  }
}

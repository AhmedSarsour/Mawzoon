@Tags(<String>['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/features/premium_home/domain/guest_habits.dart';
import 'package:mawzoon/features/premium_home/presentation/premium_home_screen.dart';
import 'package:mawzoon/features/premium_home/presentation/welcome_screen.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

/// The premium home as pixels, with the real bundled fonts and photos, so a
/// reviewer sees what a guest sees.
void main() {
  const BundledMawzoonFonts fonts = BundledMawzoonFonts();
  final DateTime now = DateTime(2026, 10, 27, 19);

  setUpAll(() async {
    Future<void> load(String family, List<String> files) async {
      final FontLoader loader = FontLoader(family);
      for (final String f in files) {
        final Uint8List bytes = File('assets/fonts/$f').readAsBytesSync();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }

    await load('IBM Plex Sans Arabic', <String>[
      'IBMPlexSansArabic-Regular.ttf',
      'IBMPlexSansArabic-Medium.ttf',
      'IBMPlexSansArabic-SemiBold.ttf',
      'IBMPlexSansArabic-Bold.ttf',
    ]);
    await load('Plus Jakarta Sans', <String>[
      'PlusJakartaSans-Regular.ttf',
      'PlusJakartaSans-Medium.ttf',
      'PlusJakartaSans-SemiBold.ttf',
      'PlusJakartaSans-Bold.ttf',
      'PlusJakartaSans-ExtraBold.ttf',
    ]);
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget home, {
    Brightness brightness = Brightness.dark,
    AppLanguage language = AppLanguage.arabic,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.of(brightness, language: language, fonts: fonts),
        locale: Locale(language.code),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        home: home,
      ),
    );
    // Decode the photos outside fake async, then let the drop finish.
    await tester.runAsync(() async {
      for (final Element e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  final GuestHabits welcomed =
      GuestHabits.fresh.welcome(PortionScale.standardBalance);

  PremiumHomeScreen home(GuestHabits h) => PremiumHomeScreen(
        store: MemoryHabitStore(h),
        habits: h,
        clock: () => now,
      );

  testWidgets('home, dark', (WidgetTester t) async {
    await shoot(t, 'premium_home_dark', home(welcomed));
  });

  testWidgets('home, light', (WidgetTester t) async {
    await shoot(
      t,
      'premium_home_light',
      home(welcomed),
      brightness: Brightness.light,
    );
  });

  testWidgets('home, English', (WidgetTester t) async {
    await shoot(
      t,
      'premium_home_en',
      home(welcomed),
      language: AppLanguage.english,
    );
  });

  testWidgets('home, returning guest', (WidgetTester t) async {
    const PlateSelection kofta = PlateSelection(
      protein: MawzoonCatalog.koftaSpicedMince,
      carb: MawzoonCatalog.wholeWheatPasta,
      fiber: MawzoonCatalog.mediterraneanSumacSalad,
      scale: PortionScale.athleticLoad,
    );
    GuestHabits h = welcomed;
    for (int i = 0; i < 3; i++) {
      h = h.recordOrder(kofta, now.subtract(Duration(days: i)));
    }
    await shoot(t, 'premium_home_returning', home(h));
  });

  testWidgets('welcome', (WidgetTester t) async {
    await shoot(
      t,
      'premium_welcome',
      WelcomeScreen(onChoose: (_) {}),
    );
  });
}

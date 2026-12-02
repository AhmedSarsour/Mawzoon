import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/measure/quantity.dart';
import 'package:mawzoon/features/manager_suite/domain/help_seen_store.dart';
import 'package:mawzoon/features/manager_suite/domain/manager_navigation.dart';
import 'package:mawzoon/features/manager_suite/domain/office_help.dart';
import 'package:mawzoon/services/shared_preferences_help_seen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final RegExp arabicIndic = RegExp('[٠-٩۰-۹]');
  final RegExp arabicLetter = RegExp('[؀-ۿ]');

  group('helpFor', () {
    for (final OfficeHelpPage page in OfficeHelpPage.values) {
      for (final AppLanguage language in AppLanguage.values) {
        test('${page.name} / ${language.name}: 3 + 3 + 1, digits 0-9', () {
          final OfficeHelp h = helpFor(page, language);
          expect(h.here, hasLength(3));
          expect(h.can, hasLength(3));
          final List<String> all = <String>[
            h.title,
            ...h.here,
            ...h.can,
            h.example,
          ];
          for (final String s in all) {
            expect(s.trim(), isNotEmpty);
            expect(arabicIndic.hasMatch(s), isFalse, reason: s);
            if (language == AppLanguage.arabic) {
              expect(arabicLetter.hasMatch(s), isTrue, reason: s);
            } else {
              expect(arabicLetter.hasMatch(s), isFalse, reason: s);
            }
          }
        });
      }
    }
  });

  test('the help writes kilograms the way the stock screen does', () {
    for (final AppLanguage language in AppLanguage.values) {
      expect(
        helpFor(OfficeHelpPage.inventory, language).example,
        contains('5 ${MeasureUnit.gram.bulk.resolve(language)}'),
      );
    }
  });

  test('every page and every Offers part has its own help', () {
    final Set<OfficeHelpPage> reached = <OfficeHelpPage>{
      for (final ManagerTab t in ManagerTab.values)
        if (t != ManagerTab.offers) helpPageFor(t),
      for (final OffersSection s in OffersSection.values)
        helpPageFor(ManagerTab.offers, s),
    };
    expect(reached, OfficeHelpPage.values.toSet());
    expect(helpPageFor(ManagerTab.offers), OfficeHelpPage.coupons);
  });

  group('SharedPreferencesHelpSeenStore', () {
    test('unseen until marked; one key per page', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferencesHelpSeenStore store =
          SharedPreferencesHelpSeenStore();
      expect(await store.seen(OfficeHelpPage.today), isFalse);
      await store.markSeen(OfficeHelpPage.today);
      expect(await store.seen(OfficeHelpPage.today), isTrue);
      expect(await store.seen(OfficeHelpPage.orders), isFalse);
      expect(
        (await SharedPreferences.getInstance())
            .getBool('office.help.seen.today'),
        isTrue,
      );
    });

    test('a store that cannot be read stays quiet (reads as seen)', () async {
      final SharedPreferencesHelpSeenStore store =
          SharedPreferencesHelpSeenStore(
        preferences: () async => throw StateError('no disk'),
      );
      expect(await store.seen(OfficeHelpPage.today), isTrue);
      await store.markSeen(OfficeHelpPage.today); // must not throw
    });
  });

  test('MemoryHelpSeenStore', () async {
    final MemoryHelpSeenStore store =
        MemoryHelpSeenStore(<OfficeHelpPage>{OfficeHelpPage.orders});
    expect(await store.seen(OfficeHelpPage.orders), isTrue);
    expect(await store.seen(OfficeHelpPage.today), isFalse);
    await store.markSeen(OfficeHelpPage.today);
    expect(await store.seen(OfficeHelpPage.today), isTrue);
  });
}

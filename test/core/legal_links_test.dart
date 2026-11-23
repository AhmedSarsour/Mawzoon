import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/config/legal_links.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';

import '../features/account/account_test_helpers.dart';
import '../features/offers/offers_fakes.dart';

void main() {
  group('LegalLinks', () {
    test('every URL is https and under the Pages host', () {
      for (final AppLanguage language in AppLanguage.values) {
        for (final Uri url in LegalLinks.all(language)) {
          expect(url.scheme, 'https', reason: '$url');
          expect(url.toString(), startsWith('${LegalLinks.host}/'));
          expect(url.toString(), isNot(contains('{{')));
        }
      }
      expect(LegalLinks.host, startsWith('https://'));
      expect(LegalLinks.host, endsWith('.github.io/Mawzoon'));
    });

    test('Arabic gets /ar/, English gets /en/; Hebrew is web-only', () {
      expect(
        LegalLinks.privacy(AppLanguage.arabic).path,
        '/Mawzoon/ar/privacy.html',
      );
      expect(
        LegalLinks.terms(AppLanguage.english).path,
        '/Mawzoon/en/terms.html',
      );
      for (final Uri url in <Uri>[
        ...LegalLinks.all(AppLanguage.arabic),
        ...LegalLinks.all(AppLanguage.english),
      ]) {
        expect(url.path, isNot(contains('/he/')));
      }
    });

    test('contact falls back to the support page while no email is set', () {
      expect(
        LegalLinks.contactLine(AppLanguage.english),
        LegalLinks.contactEmail.isEmpty
            ? LegalLinks.support(AppLanguage.english).toString()
            : LegalLinks.contactEmail,
      );
    });
  });

  group('account sheet', () {
    testWidgets('shows Privacy, Terms and Delete in Arabic', (tester) async {
      final OffersController c = controllerFor(FakeOffers(snap: snapshot()));
      await c.load();
      await pumpAccount(tester, controller: c, deleter: FakeDeleter());
      expect(find.byKey(const ValueKey<String>('account.legal.privacy')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('account.legal.terms')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('account.delete')),
          findsOneWidget);
      expect(find.text('الخصوصية'), findsOneWidget);
      expect(find.text('الشروط'), findsOneWidget);
      expect(find.text('حذف حسابي'), findsOneWidget);
    });

    testWidgets('Privacy opens the Arabic privacy page', (tester) async {
      final List<Uri> opened = <Uri>[];
      final OffersController c = controllerFor(FakeOffers(snap: snapshot()));
      await c.load();
      await pumpAccount(
        tester,
        controller: c,
        openUrl: (Uri url) async {
          opened.add(url);
          return true;
        },
      );
      await tester.tap(find.text('الخصوصية'));
      await tester.pump();
      await tester.tap(find.text('الشروط'));
      await tester.pump();
      expect(opened, <Uri>[
        LegalLinks.privacy(AppLanguage.arabic),
        LegalLinks.terms(AppLanguage.arabic),
      ]);
    });

    testWidgets('no browser: a toast shows the plain address', (tester) async {
      final OffersController c = controllerFor(FakeOffers(snap: snapshot()));
      await c.load();
      await pumpAccount(tester, controller: c, openUrl: (Uri _) async => false);
      await tester.tap(find.text('الخصوصية'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining(LegalLinks.privacy(AppLanguage.arabic).toString()),
        findsOneWidget,
      );
    });

    testWidgets('with no account scope (kiosk, counter) there is no delete or '
        'switch row, but the legal links stay', (tester) async {
      final OffersController c = controllerFor(FakeOffers(snap: snapshot()));
      await c.load();
      await pumpAccount(tester, controller: c, scope: false);
      expect(find.byKey(const ValueKey<String>('account.delete')), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('account.analytics')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey<String>('account.legal.privacy')),
          findsOneWidget);
    });
  });
}

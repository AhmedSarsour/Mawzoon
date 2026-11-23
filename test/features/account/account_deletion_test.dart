import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/features/account/domain/account_deletion.dart';
import 'package:mawzoon/features/account/domain/past_order.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/services/supabase_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offers/offers_fakes.dart';
import 'account_test_helpers.dart';

void main() {
  group('server codes', () {
    test('each code means one outcome; unknown means failed', () {
      expect(deleteOutcomeFromCode('active_order'), DeleteOutcome.activeOrder);
      expect(
          deleteOutcomeFromCode('refund_pending'), DeleteOutcome.refundPending);
      expect(deleteOutcomeFromCode('staff_account'), DeleteOutcome.staffAccount);
      expect(deleteOutcomeFromCode(' active_order\n'), DeleteOutcome.activeOrder);
      expect(deleteOutcomeFromCode('not_signed_in'), DeleteOutcome.deleted);
      expect(deleteOutcomeFromCode('boom'), DeleteOutcome.failed);
      expect(deleteOutcomeFromCode(null), DeleteOutcome.failed);
    });
  });

  group('SupabaseAccountDeleter: the local session is touched only on ok', () {
    late int signOuts;
    late int sessions;
    late int wipes;

    SupabaseAccountDeleter deleter(Future<Object?> Function() call) =>
        SupabaseAccountDeleter(
          callDelete: call,
          signOutLocal: () async => signOuts++,
          ensureSession: () async {
            sessions++;
            return true;
          },
          wipeDevice: () async => wipes++,
        );

    setUp(() {
      signOuts = 0;
      sessions = 0;
      wipes = 0;
    });

    test('{"ok": true}: wipes, signs out locally, starts a new guest', () async {
      final DeleteOutcome o = await deleter(
        () async => <String, dynamic>{'ok': true},
      ).deleteMyAccount();
      expect(o, DeleteOutcome.deleted);
      expect((wipes, signOuts), (1, 1));
      expect(sessions, 2); // before the call, and the fresh guest after
    });

    for (final (String code, DeleteOutcome want) in <(String, DeleteOutcome)>[
      ('active_order', DeleteOutcome.activeOrder),
      ('refund_pending', DeleteOutcome.refundPending),
      ('staff_account', DeleteOutcome.staffAccount),
      ('mystery', DeleteOutcome.failed),
    ]) {
      test('error $code: stays signed in', () async {
        final DeleteOutcome o = await deleter(
          () async => throw PostgrestException(message: code, code: 'P0001'),
        ).deleteMyAccount();
        expect(o, want);
        expect((wipes, signOuts), (0, 0));
        expect(sessions, 1);
      });
    }

    test('network error: stays signed in', () async {
      final DeleteOutcome o = await deleter(
        () async => throw Exception('offline'),
      ).deleteMyAccount();
      expect(o, DeleteOutcome.failed);
      expect((wipes, signOuts), (0, 0));
    });

    test('an answer that is not ok: stays signed in', () async {
      for (final Object? answer in <Object?>[
        null,
        <String, dynamic>{'ok': false},
        <String, dynamic>{},
        'ok',
      ]) {
        final DeleteOutcome o = await deleter(() async => answer).deleteMyAccount();
        expect(o, DeleteOutcome.failed, reason: '$answer');
      }
      expect((wipes, signOuts), (0, 0));
    });

    test('a second delete ("not signed in") counts as done', () async {
      final DeleteOutcome o = await deleter(
        () async => throw PostgrestException(
          message: 'not_signed_in',
          code: 'P0001',
        ),
      ).deleteMyAccount();
      expect(o, DeleteOutcome.deleted);
      expect(signOuts, 1);
    });
  });

  group('copy', () {
    test('losses read with agreeing Arabic nouns and English digits', () {
      expect(
        deleteLossLines(
          const DeleteLosses(stamps: '6/10', rewards: 2, plateCredits: 3),
          AppLanguage.arabic,
        ),
        <String>[
          'أختامك: ⁦6/10⁩',
          'مكافآتك غير المستخدمة: مكافأتان',
          'أطباق خطتك المتبقية: 3 أطباق',
        ],
      );
      expect(rewardsCounted(1, AppLanguage.arabic), 'مكافأة واحدة');
      expect(rewardsCounted(11, AppLanguage.arabic), '11 مكافأة');
      expect(rewardsCounted(5, AppLanguage.english), '5 rewards');
      final String all = <String>[
        ...deleteLossLines(
          const DeleteLosses(stamps: '6/10', rewards: 12, plateCredits: 12),
          AppLanguage.arabic,
        ),
        prepaidPlatesNotice(12, AppLanguage.arabic, contact: 'a@b.c')!,
      ].join();
      expect(RegExp('[٠-٩]').hasMatch(all), isFalse);
    });

    test('no plates left: no refund notice', () {
      expect(prepaidPlatesNotice(0, AppLanguage.arabic, contact: 'x'), isNull);
      expect(
        prepaidPlatesNotice(3, AppLanguage.english, contact: 'x@y.z'),
        contains('3 plates'),
      );
    });
  });

  group('delete flow in the account sheet', () {
    Future<OffersController> signedInController(FakeOffers fake) async {
      final OffersController c = controllerFor(fake);
      await c.load();
      return c;
    }

    final OffersSnapshot withStamps = snapshot(
      credits: 3,
      loyalty: const LoyaltyCard(stamps: 6, target: 10, lifetime: 6),
    );

    testWidgets('the confirm sheet lists losses, the refund line and what we '
        'keep', (tester) async {
      final OffersController c =
          await signedInController(FakeOffers(snap: withStamps));
      await pumpAccount(tester, controller: c, deleter: FakeDeleter());
      await tester.tap(find.byKey(const ValueKey<String>('account.delete')));
      await settle(tester);
      expect(find.text('حذف حسابك نهائيًا؟'), findsOneWidget);
      expect(find.textContaining('أطباق خطتك المتبقية: 3 أطباق'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('delete.prepaid')), findsOneWidget);
      expect(find.textContaining('7 سنوات'), findsOneWidget);
      expect(find.text('احذف نهائيًا'), findsOneWidget);
    });

    testWidgets('cancel deletes nothing', (tester) async {
      final FakeDeleter d = FakeDeleter();
      final OffersController c =
          await signedInController(FakeOffers(snap: withStamps));
      await pumpAccount(tester, controller: c, deleter: d);
      await tester.tap(find.byKey(const ValueKey<String>('account.delete')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey<String>('delete.cancel')));
      await settle(tester);
      expect(d.calls, 0);
      expect(find.text('حسابي'), findsOneWidget);
    });

    testWidgets('success: old stamps and orders are gone, a toast confirms, '
        'the sheet closes', (tester) async {
      final FakeOffers fake = FakeOffers(snap: withStamps);
      final OffersController c = await signedInController(fake);
      final FakeDeleter d = FakeDeleter();
      // The server now has a brand-new guest.
      d.onDeleted = () => fake.snap = snapshot(phoneVerified: false);
      final FakeHistory history = FakeHistory(<HistoryOrder>[]);
      await pumpAccount(tester, controller: c, deleter: d, history: history);
      expect(find.text('6/10'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('account.delete')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey<String>('delete.confirm')));
      await tester.pump();
      // Double tap while the call is in flight: still one call.
      await tester.tap(find.byKey(const ValueKey<String>('delete.confirm')),
          warnIfMissed: false);
      await settle(tester);

      expect(d.calls, 1);
      expect(c.snapshot?.phoneVerified, isFalse);
      expect(c.snapshot?.loyalty, isNull);
      expect(find.text('6/10'), findsNothing);
      expect(find.text('حسابي'), findsNothing); // sheet closed
      expect(find.text('تم حذف حسابك'), findsOneWidget);
    });

    testWidgets('active order: button disabled with the reason; stays signed '
        'in', (tester) async {
      final FakeDeleter d = FakeDeleter(DeleteOutcome.activeOrder);
      final OffersController c =
          await signedInController(FakeOffers(snap: withStamps));
      await pumpAccount(tester, controller: c, deleter: d);
      await tester.tap(find.byKey(const ValueKey<String>('account.delete')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey<String>('delete.confirm')));
      await settle(tester);
      expect(find.byKey(const ValueKey<String>('delete.blocked')), findsOneWidget);
      expect(find.textContaining('بعد وصول طلبك'), findsOneWidget);
      // Disabled: a second tap does nothing.
      await tester.tap(find.byKey(const ValueKey<String>('delete.confirm')),
          warnIfMissed: false);
      await settle(tester);
      expect(d.calls, 1);
      expect(c.snapshot?.loyalty?.stamps, 6);
      expect(find.text('حسنًا'), findsOneWidget);
    });

    testWidgets('failure: message shown, button live for a retry, nothing '
        'cleared', (tester) async {
      final FakeDeleter d = FakeDeleter(DeleteOutcome.failed);
      final OffersController c =
          await signedInController(FakeOffers(snap: withStamps));
      await pumpAccount(tester, controller: c, deleter: d);
      await tester.tap(find.byKey(const ValueKey<String>('account.delete')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey<String>('delete.confirm')));
      await settle(tester);
      expect(find.byKey(const ValueKey<String>('delete.refusal')), findsOneWidget);
      d.outcome = DeleteOutcome.deleted;
      // The refusal line pushes the button down; the sheet scrolls.
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('delete.confirm')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('delete.confirm')));
      await settle(tester);
      expect(d.calls, 2);
      expect(find.text('تم حذف حسابك'), findsOneWidget);
    });

    testWidgets('a guest with no phone sees "Delete my data"', (tester) async {
      final OffersController c = await signedInController(
        FakeOffers(snap: snapshot(phoneVerified: false)),
      );
      await pumpAccount(tester, controller: c, deleter: FakeDeleter());
      expect(find.text('حذف بياناتي'), findsOneWidget);
      expect(find.text('حذف حسابي'), findsNothing);
    });
  });

  test('OffersController.reset forgets the old account', () async {
    final FakeOffers fake = FakeOffers(snap: snapshot());
    final OffersController c = controllerFor(fake);
    await c.load();
    expect(c.snapshot, isNotNull);
    c.reset();
    expect(c.snapshot, isNull);
    expect(c.serverNow, isNull);
    expect(c.referral, isNull);
  });
}

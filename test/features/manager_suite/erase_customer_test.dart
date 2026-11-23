import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/manager_suite/domain/customer_erasure.dart';
import 'package:mawzoon/features/manager_suite/presentation/erase_customer_sheet.dart';
import 'package:mawzoon/services/office_wire.dart';

import '../account/account_test_helpers.dart';
import '../offers/offers_fakes.dart';

final class _Eraser implements CustomerEraser {
  ErasePreviewAnswer previewAnswer = const ErasePreviewAnswer(
    EraseResult.ok,
    ErasePreview(
      phoneTail: '18',
      orders: 3,
      lastOrderNumber: 214,
    ),
  );
  EraseResult eraseAnswer = EraseResult.ok;
  final List<String> previewed = <String>[];
  final List<String> erased = <String>[];

  @override
  Future<ErasePreviewAnswer> preview(String e164) async {
    previewed.add(e164);
    return previewAnswer;
  }

  @override
  Future<EraseResult> erase(String e164) async {
    erased.add(e164);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return eraseAnswer;
  }
}

Future<void> _open(WidgetTester tester, CustomerEraser eraser) async {
  await phoneSurface(tester);
  await tester.pumpWidget(
    offersApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: ElevatedButton(
            onPressed: () => showEraseCustomerSheet(context, eraser: eraser),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await settle(tester);
}

Future<void> _lookUp(WidgetTester tester, [String number = '054-123-4518']) async {
  await tester.enterText(
    find.byKey(const ValueKey<String>('erase.phone')),
    number,
  );
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey<String>('erase.lookup')));
  await settle(tester);
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final Finder f = find.byKey(ValueKey<String>(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  test('codes and the preview answer read correctly', () {
    expect(eraseResultFromCode('manager_only'), EraseResult.notManager);
    expect(eraseResultFromCode('not_found'), EraseResult.notFound);
    expect(eraseResultFromCode('staff_account'), EraseResult.staffAccount);
    expect(eraseResultFromCode('active_order'), EraseResult.activeOrder);
    expect(eraseResultFromCode('refund_pending'), EraseResult.refundPending);
    expect(eraseResultFromCode('x'), EraseResult.failed);
    final ErasePreview p = erasePreviewFrom(<String, dynamic>{
      'preview': true,
      'phone_tail': '18',
      'orders': 3,
      'last_order_number': 214,
      'last_order_at': '2026-11-20T10:00:00Z',
    });
    expect((p.phoneTail, p.orders, p.lastOrderNumber), ('18', 3, 214));
    expect(p.lastOrderAt, isNotNull);
    expect(
      erasePreviewFrom(<String, dynamic>{'phone_tail': '18', 'orders': 0})
          .lastOrderNumber,
      isNull,
    );
  });

  testWidgets('preview first; the red button needs the ownership tick',
      (tester) async {
    final _Eraser e = _Eraser();
    await _open(tester, e);
    // Nothing to erase until a valid number is looked up.
    expect(find.byKey(const ValueKey<String>('erase.confirm')), findsNothing);
    await _lookUp(tester);
    expect(e.previewed, <String>['+972541234518']);
    expect(find.byKey(const ValueKey<String>('erase.preview')), findsOneWidget);
    expect(find.textContaining('M-214'), findsOneWidget);
    expect(find.textContaining('3 طلبات'), findsOneWidget);

    // Not ticked: the red button does nothing.
    await tester.tap(find.byKey(const ValueKey<String>('erase.confirm')),
        warnIfMissed: false);
    await settle(tester);
    expect(e.erased, isEmpty);

    await _tapKey(tester, 'erase.verified');
    await tester.pump();
    await _tapKey(tester, 'erase.confirm');
    await tester.pump();
    // A second tap while the call is in flight is ignored.
    await tester.tap(find.byKey(const ValueKey<String>('erase.confirm')),
        warnIfMissed: false);
    await settle(tester);
    expect(e.erased, <String>['+972541234518']);
    expect(find.byKey(const ValueKey<String>('erase.done')), findsOneWidget);
  });

  testWidgets('not found: says so and offers no red button', (tester) async {
    final _Eraser e = _Eraser()
      ..previewAnswer = const ErasePreviewAnswer(EraseResult.notFound);
    await _open(tester, e);
    await _lookUp(tester);
    expect(find.textContaining('لا يوجد حساب مؤكَّد'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('erase.confirm')), findsNothing);
  });

  testWidgets('a refused erase shows the reason and erases nothing',
      (tester) async {
    final _Eraser e = _Eraser()..eraseAnswer = EraseResult.activeOrder;
    await _open(tester, e);
    await _lookUp(tester);
    await _tapKey(tester, 'erase.verified');
    await tester.pump();
    await _tapKey(tester, 'erase.confirm');
    await settle(tester);
    expect(find.byKey(const ValueKey<String>('erase.problem')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('erase.done')), findsNothing);
  });

  testWidgets('editing the number clears the preview and the tick',
      (tester) async {
    final _Eraser e = _Eraser();
    await _open(tester, e);
    await _lookUp(tester);
    await tester.tap(find.byKey(const ValueKey<String>('erase.verified')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey<String>('erase.phone')),
      '0541234519',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('erase.preview')), findsNothing);
    expect(find.byKey(const ValueKey<String>('erase.confirm')), findsNothing);
  });

  testWidgets('a number that is not an Israeli mobile cannot be looked up',
      (tester) async {
    final _Eraser e = _Eraser();
    await _open(tester, e);
    await tester.enterText(
      find.byKey(const ValueKey<String>('erase.phone')),
      '123',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('erase.lookup')),
        warnIfMissed: false);
    await settle(tester);
    expect(e.previewed, isEmpty);
  });
}

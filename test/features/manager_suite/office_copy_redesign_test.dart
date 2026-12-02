import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/measure/quantity.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/features/manager_suite/domain/attention.dart';
import 'package:mawzoon/features/manager_suite/domain/attention_copy.dart';
import 'package:mawzoon/features/manager_suite/domain/inventory_ledger.dart';
import 'package:mawzoon/features/manager_suite/domain/office.dart';
import 'package:mawzoon/features/manager_suite/domain/office_copy.dart';
import 'package:mawzoon/features/manager_suite/domain/office_help.dart';
import 'package:mawzoon/features/manager_suite/domain/raw_ingredient.dart';
import 'package:mawzoon/features/manager_suite/domain/stock_summary.dart';
import 'package:mawzoon/features/manager_suite/presentation/office_today_screen.dart';

void main() {
  const AppLanguage ar = AppLanguage.arabic;
  final DateTime now = DateTime(2026, 12, 2, 18);

  group('attention copy', () {
    String title(AttentionItem i) => describeAttention(i, ar, now: now).title;

    test('unpaid orders agree with their number', () {
      expect(title(const UnpaidAttention(1)), 'طلب واحد لم يُدفع بعد');
      expect(title(const UnpaidAttention(2)), 'طلبان لم يُدفعا بعد');
      expect(title(const UnpaidAttention(3)), '3 طلبات لم تُدفع بعد');
      expect(title(const UnpaidAttention(11)), '11 طلبًا لم يُدفع بعد');
    });

    test('a coupon counts calendar days, not 24-hour blocks', () {
      CouponEndingAttention ends(DateTime at) =>
          CouponEndingAttention(code: 'X', endsAt: at);
      expect(title(ends(DateTime(2026, 12, 2, 23))), contains('ينتهي اليوم'));
      // 6 hours away, but tomorrow.
      expect(title(ends(DateTime(2026, 12, 3))), contains('ينتهي غدًا'));
      expect(title(ends(DateTime(2026, 12, 4, 1))), contains('بعد يومين'));
      expect(title(ends(DateTime(2026, 12, 5, 23))), contains('بعد 3 أيام'));
    });

    test('an unknown component shows its id, never nothing', () {
      expect(title(const SoldOutAttention(<String>['x.y'])), 'نفد: x.y');
    });
  });

  test('search help promises what the server matches: 2 digits', () {
    for (final AppLanguage l in AppLanguage.values) {
      final OfficeHelp h = helpFor(OfficeHelpPage.orders, l);
      final String all = <String>[...h.here, ...h.can, h.example].join(' ');
      expect(all, isNot(contains('4')), reason: all);
    }
  });

  test('recipes help promises no note or author the screen lacks', () {
    final OfficeHelp h = helpFor(OfficeHelpPage.recipes, AppLanguage.english);
    final String all = <String>[...h.here, ...h.can, h.example].join(' ');
    expect(all.toLowerCase(), isNot(contains('note')));
    expect(all.toLowerCase(), isNot(contains('whom')));
  });

  test('the funnel sentence: share of those who got that far; none if even',
      () {
    OfficeFunnel f(int open, int viewed) => OfficeFunnel(
          appOpen: open,
          plateViewed: viewed,
          orderTapped: viewed,
          orderPlaced: viewed,
          oldestEventAt: null,
        );
    expect(funnelDropText(f(200, 50), AppLanguage.english), contains('75%'));
    expect(funnelDropText(f(0, 0), AppLanguage.english), isNull);
    expect(funnelDropText(f(9, 9), AppLanguage.english), isNull);
  });

  group('stock summary', () {
    test('a manager\'s decision is counted nowhere', () {
      expect(
        bucketOf(
          const SoldOut(reason: SoldOutReason.takenOff, portionsRemaining: 40),
        ),
        isNull,
      );
    });

    test('an ingredient is judged on the dish that draws on it hardest', () {
      final InventoryLedger ledger = InventoryLedger();
      expect(
        ingredientStatus(ledger, RawStore.parsley)!.portionsRemaining,
        0,
      );
      ledger.setCount(RawStore.parsley, Quantity.kilograms(50));
      expect(ingredientStatus(ledger, RawStore.parsley), isA<InStock>());
    });

    test('captions agree: 1, 2, 3, 11', () {
      expect(bucketCaption(StockBucket.out, 1, ar), 'صنف نفد');
      expect(bucketCaption(StockBucket.out, 2, ar), 'صنفان نفدا');
      expect(bucketCaption(StockBucket.out, 3, ar), 'أصناف نفدت');
      expect(bucketCaption(StockBucket.out, 11, ar), 'صنفًا نفد');
    });
  });

  test('the hours painter repaints when only the peak colour changes', () {
    final List<int> hours = List<int>.filled(24, 1);
    HoursPainter p(Color? peak) => HoursPainter(
          byHour: hours,
          bar: const Color(0xFF000000),
          axis: const Color(0xFF000000),
          label: const Color(0xFF000000),
          peakLabel: const Color(0xFF000000),
          peakBar: peak,
        );
    expect(p(const Color(0xFFFF0000)).shouldRepaint(p(null)), isTrue);
    expect(p(null).shouldRepaint(p(null)), isFalse);
  });
}

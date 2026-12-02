import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/manager_suite/domain/attention.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';

void main() {
  final DateTime now = DateTime.utc(2026, 12, 2, 18);

  const SoldOut buffer = SoldOut(
    reason: SoldOutReason.belowSafetyBuffer,
    portionsRemaining: 3,
  );
  const SoldOut takenOff = SoldOut(
    reason: SoldOutReason.takenOff,
    portionsRemaining: 40,
  );
  const SoldOut notReleased = SoldOut(
    reason: SoldOutReason.notReleased,
    portionsRemaining: 0,
  );

  AdminCoupon coupon(String code, {DateTime? endsAt, bool active = true}) =>
      AdminCoupon(
        code: code,
        kind: CouponKind.percent,
        value: 1000,
        endsAt: endsAt,
        active: active,
      );

  List<AttentionItem> run({
    MenuAvailability? availability,
    int? unpaid,
    List<AdminCoupon>? coupons,
    int cap = 10,
  }) =>
      attentionItems(
        now: now,
        cap: cap,
        couponWarnDays: 3,
        availability: availability,
        unpaidOrders: unpaid,
        coupons: coupons,
      );

  group('stock', () {
    test("a manager's choice is not a problem; the count's is", () {
      final List<AttentionItem> items = run(
        availability: const MenuAvailability(<String, StockStatus>{
          'chips': takenOff,
          'drop': notReleased,
          'lemon': buffer,
        }),
      );
      expect(items, hasLength(1));
      expect(
        (items.single as SoldOutAttention).componentIds,
        <String>['lemon'],
      );
    });

    test('low items group into one line, fewest portions first, then id', () {
      final List<AttentionItem> items = run(
        availability: const MenuAvailability(<String, StockStatus>{
          'b': RunningLow(portionsRemaining: 9),
          'a': RunningLow(portionsRemaining: 9),
          'c': RunningLow(portionsRemaining: 6),
          'd': InStock(portionsRemaining: 80),
        }),
      );
      expect(items.single, isA<RunningLowAttention>());
      expect((items.single as RunningLowAttention).components, <(String, int)>[
        ('c', 6),
        ('a', 9),
        ('b', 9),
      ]);
    });

    test('stockNeedsAttention ignores a dish taken off by hand', () {
      expect(
        stockNeedsAttention(
          const MenuAvailability(<String, StockStatus>{'x': takenOff}),
        ),
        isFalse,
      );
      expect(
        stockNeedsAttention(
          const MenuAvailability(<String, StockStatus>{
            'x': RunningLow(portionsRemaining: 7),
          }),
        ),
        isTrue,
      );
      expect(stockNeedsAttention(MenuAvailability.everything), isFalse);
    });
  });

  test('worst first: sold out, unpaid, low, coupons', () {
    final List<AttentionItem> items = run(
      availability: const MenuAvailability(<String, StockStatus>{
        'low': RunningLow(portionsRemaining: 8),
        'out': buffer,
      }),
      unpaid: 2,
      coupons: <AdminCoupon>[
        coupon('X', endsAt: now.add(const Duration(days: 1))),
      ],
    );
    expect(items.map((AttentionItem i) => i.runtimeType), <Type>[
      SoldOutAttention,
      UnpaidAttention,
      RunningLowAttention,
      CouponEndingAttention,
    ]);
  });

  test('no unpaid orders, no line', () {
    expect(run(unpaid: 0), isEmpty);
    expect(run(), isEmpty);
  });

  group('coupons', () {
    test('only active, dated, future, within the window; soonest first', () {
      final List<AttentionItem> items = run(
        coupons: <AdminCoupon>[
          coupon('LATER', endsAt: now.add(const Duration(days: 2))),
          coupon(
            'OFF',
            endsAt: now.add(const Duration(days: 1)),
            active: false,
          ),
          coupon('FOREVER'),
          coupon('GONE', endsAt: now.subtract(const Duration(minutes: 1))),
          coupon('FAR', endsAt: now.add(const Duration(days: 3, minutes: 1))),
          coupon('EDGE', endsAt: now.add(const Duration(days: 3))),
          coupon('SOON', endsAt: now.add(const Duration(hours: 5))),
        ],
      );
      expect(
        items.map((AttentionItem i) => (i as CouponEndingAttention).code),
        <String>['SOON', 'LATER', 'EDGE'],
      );
    });
  });

  test('the cap keeps the worst', () {
    final List<AttentionItem> items = run(
      availability: const MenuAvailability(<String, StockStatus>{'o': buffer}),
      unpaid: 1,
      coupons: <AdminCoupon>[
        coupon('X', endsAt: now.add(const Duration(days: 1))),
      ],
      cap: 2,
    );
    expect(items.map((AttentionItem i) => i.runtimeType), <Type>[
      SoldOutAttention,
      UnpaidAttention,
    ]);
    expect(run(unpaid: 3, cap: 0), isEmpty);
  });
}

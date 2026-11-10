import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';
import 'package:mawzoon/services/offers_admin_wire.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('a plan survives the trip to the server and back', () {
    const AdminPlan plan = AdminPlan(
      code: 'plates_12',
      nameAr: '12 طبقًا',
      nameEn: '12 plates',
      price: Money(51600),
      plates: 12,
      earlyAccessHours: 48,
      rolloverCap: 4,
      sortOrder: 1,
    );
    final Map<String, Object?> json = adminPlanJson(plan);
    expect(json['price_minor_units'], 51600);
    final AdminPlan back = adminPlanFrom(<String, dynamic>{...json});
    expect(back.code, plan.code);
    expect(back.price, plan.price);
    expect(back.earlyAccessHours, 48);
    expect(back.isPack, isFalse);
  });

  test('a coupon goes out in UTC and keeps its kind and value', () {
    final AdminCoupon coupon = AdminCoupon(
      code: 'FIRST20',
      kind: CouponKind.percent,
      value: 2000,
      firstOrderOnly: true,
      maxRedemptions: 100,
      endsAt: DateTime.utc(2026, 12, 31, 20, 59),
    );
    final Map<String, Object?> json = adminCouponJson(coupon);
    expect(json['kind'], 'percent');
    expect(json['value'], 2000);
    expect(json['ends_at'], '2026-12-31T20:59:00.000Z');
    final AdminCoupon back = adminCouponFrom(<String, dynamic>{...json});
    expect(back.kind, CouponKind.percent);
    expect(back.maxRedemptions, 100);
    expect(back.firstOrderOnly, isTrue);
  });

  test('a sale row reads its refund state', () {
    final AdminSale open = adminSaleFrom(<String, dynamic>{
      'id': 's1',
      'plan_code': 'plates_12',
      'amount_minor_units': 51600,
      'created_at': '2026-11-01T10:00:00Z',
      'refund_minor_units': null,
      'refunded_at': null,
    });
    expect(open.refunded, isFalse);
    final AdminSale done = adminSaleFrom(<String, dynamic>{
      'id': 's2',
      'plan_code': 'plates_12',
      'amount_minor_units': 51600,
      'created_at': '2026-11-01T10:00:00Z',
      'refund_minor_units': 12900,
      'refunded_at': '2026-11-02T10:00:00Z',
    });
    expect(done.refunded, isTrue);
    expect(done.refund, const Money(12900));
  });

  test('the refund answer carries the amount and the replay flag', () {
    final RefundOutcome o = refundOutcomeFrom(<String, dynamic>{
      'refund_minor_units': 4300,
      'already_refunded': true,
    });
    expect(o.amount, const Money(4300));
    expect(o.alreadyRefunded, isTrue);
  });

  test('errors map to what a manager can act on', () {
    expect(
      adminResultFromError(
        const PostgrestException(message: 'm', code: '42501'),
      ),
      AdminResult.notManager,
    );
    expect(
      adminResultFromError(
        const PostgrestException(message: 'm', code: '23514'),
      ),
      AdminResult.invalid,
    );
    expect(
      adminResultFromError(
        const PostgrestException(message: 'm', code: '22P02'),
      ),
      AdminResult.invalid,
    );
    expect(
      adminResultFromError(const PostgrestException(message: 'm', code: '500')),
      AdminResult.failed,
    );
    expect(adminResultFromError(Exception('offline')), AdminResult.failed);
  });
}

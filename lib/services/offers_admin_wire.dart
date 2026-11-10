import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../core/pricing/money.dart';
import '../core/pricing/offer_discount.dart';
import '../features/manager_suite/domain/offers_admin.dart';

// How the manager's offer rows read and write
// (supabase/migrations/20261101130000_module14_offers.sql). Pure: no client.

DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// A `plans` row.
AdminPlan adminPlanFrom(Map<String, dynamic> r) => AdminPlan(
      code: r['code'] as String,
      nameAr: r['name_ar'] as String,
      nameEn: r['name_en'] as String,
      price: Money((r['price_minor_units'] as num).toInt()),
      plates: (r['plates'] as num).toInt(),
      memberBasisPoints: (r['member_basis_points'] as num).toInt(),
      earlyAccessHours: (r['early_access_hours'] as num).toInt(),
      periodDays: (r['period_days'] as num).toInt(),
      rolloverCap: (r['rollover_cap'] as num).toInt(),
      isPack: r['is_pack'] as bool,
      active: r['active'] as bool,
      sortOrder: (r['sort_order'] as num).toInt(),
    );

/// The argument of `upsert_plan(p jsonb)`.
Map<String, Object?> adminPlanJson(AdminPlan p) => <String, Object?>{
      'code': p.code,
      'name_ar': p.nameAr,
      'name_en': p.nameEn,
      'price_minor_units': p.price.minorUnits,
      'plates': p.plates,
      'member_basis_points': p.memberBasisPoints,
      'early_access_hours': p.earlyAccessHours,
      'period_days': p.periodDays,
      'rollover_cap': p.rolloverCap,
      'is_pack': p.isPack,
      'active': p.active,
      'sort_order': p.sortOrder,
    };

/// A `coupons` row.
AdminCoupon adminCouponFrom(Map<String, dynamic> r) => AdminCoupon(
      code: r['code'] as String,
      kind: r['kind'] == 'percent' ? CouponKind.percent : CouponKind.fixed,
      value: (r['value'] as num).toInt(),
      firstOrderOnly: r['first_order_only'] as bool,
      minPlate: Money((r['min_plate_minor_units'] as num).toInt()),
      maxRedemptions: (r['max_redemptions'] as num?)?.toInt(),
      perPhoneLimit: (r['per_phone_limit'] as num).toInt(),
      startsAt: _time(r['starts_at']),
      endsAt: _time(r['ends_at']),
      active: r['active'] as bool,
    );

/// The argument of `upsert_coupon(p jsonb)`. Times go as UTC.
Map<String, Object?> adminCouponJson(AdminCoupon c) => <String, Object?>{
      'code': c.code,
      'kind': c.kind == CouponKind.percent ? 'percent' : 'fixed',
      'value': c.value,
      'first_order_only': c.firstOrderOnly,
      'min_plate_minor_units': c.minPlate.minorUnits,
      'max_redemptions': c.maxRedemptions,
      'per_phone_limit': c.perPhoneLimit,
      'starts_at': c.startsAt?.toUtc().toIso8601String(),
      'ends_at': c.endsAt?.toUtc().toIso8601String(),
      'active': c.active,
    };

/// A `dish_drops` row.
AdminDrop adminDropFrom(Map<String, dynamic> r) => AdminDrop(
      itemId: r['item_id'] as String,
      publicFrom: DateTime.parse(r['public_from'] as String),
    );

/// A `plan_sales` row.
AdminSale adminSaleFrom(Map<String, dynamic> r) => AdminSale(
      id: r['id'] as String,
      planCode: r['plan_code'] as String,
      amount: Money((r['amount_minor_units'] as num).toInt()),
      createdAt: DateTime.parse(r['created_at'] as String),
      refund: switch (r['refund_minor_units']) {
        final num n => Money(n.toInt()),
        _ => null,
      },
      refundedAt: _time(r['refunded_at']),
    );

/// `refund_plan_sale`'s answer.
RefundOutcome refundOutcomeFrom(Map<String, dynamic> r) => RefundOutcome(
      AdminResult.ok,
      amount: Money((r['refund_minor_units'] as num).toInt()),
      alreadyRefunded: r['already_refunded'] == true,
    );

/// What a failed manager call means. A Postgres answer means nothing changed;
/// no answer (a network error, an HTTP status) is just a failure.
AdminResult adminResultFromError(Object error) {
  if (error is! PostgrestException) return AdminResult.failed;
  final String? code = error.code;
  if (code == '42501') return AdminResult.notManager;
  // 23xxx: a constraint (price > 0, code format); 22xxx: a bad value.
  if (code != null && (code.startsWith('23') || code.startsWith('22'))) {
    return AdminResult.invalid;
  }
  return AdminResult.failed;
}

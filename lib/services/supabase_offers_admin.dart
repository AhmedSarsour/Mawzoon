import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/manager_suite/domain/offers_admin.dart';
import 'offers_admin_wire.dart';
import 'supabase_service.dart';

/// The manager's offer tools on Supabase. Reads use the staff read policy;
/// writes are the `is_manager`-checked functions.
final class SupabaseOffersAdmin implements OffersAdmin {
  /// Creates the gateway. The client is resolved on each call.
  SupabaseOffersAdmin({
    SupabaseClient Function()? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? (() => SupabaseService.client);

  final SupabaseClient Function() _client;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  Future<List<T>?> _rows<T>(
    Future<List<Map<String, dynamic>>> Function(SupabaseClient) read,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final List<Map<String, dynamic>> rows =
          await read(_client()).timeout(timeout);
      return <T>[for (final Map<String, dynamic> r in rows) parse(r)];
    } catch (error) {
      debugPrint('Offers admin read failed: $error');
      return null;
    }
  }

  Future<AdminResult> _write(
    String fn,
    Map<String, Object?> params,
  ) async {
    try {
      await _client().rpc<Object?>(fn, params: params).timeout(timeout);
      return AdminResult.ok;
    } catch (error) {
      debugPrint('$fn failed: $error');
      return adminResultFromError(error);
    }
  }

  @override
  Future<bool> isManager() async {
    try {
      final Object? answer =
          await _client().rpc<Object?>('is_manager').timeout(timeout);
      return answer == true;
    } catch (error) {
      debugPrint('is_manager failed: $error');
      return false;
    }
  }

  @override
  Future<List<AdminPlan>?> plans() => _rows(
        (SupabaseClient c) => c.from('plans').select().order('sort_order'),
        adminPlanFrom,
      );

  @override
  Future<AdminResult> savePlan(AdminPlan plan) =>
      _write('upsert_plan', <String, Object?>{'p': adminPlanJson(plan)});

  @override
  Future<List<AdminCoupon>?> coupons() => _rows(
        (SupabaseClient c) =>
            c.from('coupons').select().order('created_at', ascending: false),
        adminCouponFrom,
      );

  @override
  Future<AdminResult> saveCoupon(AdminCoupon coupon) =>
      _write('upsert_coupon', <String, Object?>{'p': adminCouponJson(coupon)});

  @override
  Future<List<AdminDrop>?> drops() => _rows(
        (SupabaseClient c) =>
            c.from('dish_drops').select().order('public_from'),
        adminDropFrom,
      );

  @override
  Future<AdminResult> setDrop(String itemId, DateTime? publicFrom) =>
      _write('set_dish_drop', <String, Object?>{
        'p_item_id': itemId,
        'p_public_from': publicFrom?.toUtc().toIso8601String(),
      });

  @override
  Future<List<AdminSale>?> sales() => _rows(
        (SupabaseClient c) => c
            .from('plan_sales')
            .select(
              'id, plan_code, amount_minor_units, created_at, '
              'refund_minor_units, refunded_at',
            )
            .order('created_at', ascending: false)
            .limit(50),
        adminSaleFrom,
      );

  @override
  Future<RefundOutcome> refund(String saleId) async {
    try {
      final Object? answer = await _client().rpc<Object?>(
        'refund_plan_sale',
        params: <String, Object?>{'p_sale_id': saleId},
      ).timeout(timeout);
      if (answer is Map<String, dynamic>) return refundOutcomeFrom(answer);
      return const RefundOutcome(AdminResult.failed);
    } catch (error) {
      debugPrint('refund_plan_sale failed: $error');
      return RefundOutcome(adminResultFromError(error));
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/cart_checkout/domain/guest_phone.dart';
import '../features/counter_desk/domain/plan_desk.dart';
import 'supabase_service.dart';

/// Selling plans, for the cashier. Staff sessions only: the server refuses others.
final class SupabasePlanCounter implements PlanDesk {
  /// Creates the desk. The client is resolved on each call.
  SupabasePlanCounter({SupabaseClient Function()? client})
      : _client = client ?? (() => SupabaseService.client);

  final SupabaseClient Function() _client;

  @override
  Future<PlanSaleResult> sell({
    required String phone,
    required String planCode,
    required String idempotencyKey,
  }) async {
    final String? e164 = israeliMobile(phone);
    if (e164 == null) return PlanSaleResult.needsVerifiedPhone;
    try {
      await _client().rpc<Object?>(
        'sell_plan',
        params: <String, Object?>{
          'p_phone': e164,
          'p_plan_code': planCode,
          'p_idempotency_key': idempotencyKey,
        },
      ).timeout(const Duration(seconds: 15));
      return PlanSaleResult.sold;
    } on PostgrestException catch (error) {
      return switch (error.message) {
        'needs_verified_phone' => PlanSaleResult.needsVerifiedPhone,
        'unknown_plan' => PlanSaleResult.unknownPlan,
        _ => PlanSaleResult.failed,
      };
    } catch (error) {
      debugPrint('sell_plan failed: $error');
      return PlanSaleResult.failed;
    }
  }
}

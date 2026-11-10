/// How selling a plan at the counter ended.
enum PlanSaleResult {
  /// Sold. Tell the guest to reopen the app.
  sold,

  /// The guest must prove that phone in their app first.
  needsVerifiedPhone,

  /// That plan is no longer on sale.
  unknownPlan,

  /// Not sent or not answered. Retrying with the same key can't sell twice.
  failed,
}

/// Records plan sales for the cashier (staff session only).
abstract interface class PlanDesk {
  /// Records a sale the cashier has been paid for. Make [idempotencyKey] once
  /// per sale and reuse it on a retry.
  Future<PlanSaleResult> sell({
    required String phone,
    required String planCode,
    required String idempotencyKey,
  });
}

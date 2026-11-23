import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/manager_suite/domain/customer_erasure.dart';
import '../features/manager_suite/domain/office.dart';
import '../features/manager_suite/domain/offers_admin.dart' show AdminResult;
import 'office_wire.dart';
import 'offers_admin_wire.dart' show adminResultFromError;
import 'supabase_service.dart';

/// The owner's office on Supabase: the `office_*` functions, which refuse
/// anyone who is not a manager. Aggregates are computed there; this app never
/// downloads raw order tables.
final class SupabaseOffice
    implements OfficeGateway, OfferSettingsAdmin, CustomerEraser {
  /// Creates the gateway. The client is resolved on each call.
  SupabaseOffice({
    SupabaseClient Function()? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? (() => SupabaseService.client);

  final SupabaseClient Function() _client;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _client().rpc<Object?>(fn, params: params).timeout(timeout);
    } catch (error) {
      debugPrint('$fn failed: $error');
      return null;
    }
  }

  @override
  Future<OfficeSummary?> summary(DateTime from, DateTime to) async =>
      switch (await _call('office_summary', <String, Object?>{
        'p_from': sqlDate(from),
        'p_to': sqlDate(to),
      })) {
        final Map<String, dynamic> row => officeSummaryFrom(row),
        _ => null,
      };

  @override
  Future<OfficeFunnel?> funnel(DateTime from, DateTime to) async =>
      switch (await _call('office_funnel', <String, Object?>{
        'p_from': sqlDate(from),
        'p_to': sqlDate(to),
      })) {
        final Map<String, dynamic> row => officeFunnelFrom(row),
        _ => null,
      };

  @override
  Future<OrdersPage?> orders({
    required DateTime from,
    required DateTime to,
    OrderFilter filter = OrderFilter.all,
    String? search,
    int? before,
    int limit = 30,
  }) async =>
      switch (await _call('office_orders', <String, Object?>{
        'p_from': sqlDate(from),
        'p_to': sqlDate(to),
        'p_status': orderFilterKey(filter),
        'p_search': search,
        'p_before_number': before,
        'p_limit': limit,
      })) {
        final Map<String, dynamic> row => ordersPageFrom(row),
        _ => null,
      };

  @override
  Future<OfficeOrderDetail?> order(String id) async =>
      switch (await _call('office_order', <String, Object?>{'p_id': id})) {
        final Map<String, dynamic> row => officeOrderDetailFrom(row),
        _ => null,
      };

  @override
  Future<List<OfficeCustomer>?> customers(
    CustomerSort sort, {
    int offset = 0,
    int limit = 50,
  }) async =>
      switch (await _call('office_customers', <String, Object?>{
        'p_sort': sort.name,
        'p_offset': offset,
        'p_limit': limit,
      })) {
        final List<dynamic> rows => officeCustomersFrom(rows),
        _ => null,
      };

  @override
  Future<ActivityPage?> activity({
    String? area,
    int? before,
    int limit = 50,
  }) async =>
      switch (await _call('office_activity', <String, Object?>{
        'p_area': area,
        'p_before_id': before,
        'p_limit': limit,
      })) {
        final Map<String, dynamic> row => activityPageFrom(row),
        _ => null,
      };

  @override
  Future<OfferSettings?> settings() async {
    try {
      final Map<String, dynamic> row = await _client()
          .from('offer_settings')
          .select()
          .limit(1)
          .single()
          .timeout(timeout);
      return offerSettingsFrom(row);
    } catch (error) {
      debugPrint('offer_settings read failed: $error');
      return null;
    }
  }

  @override
  Future<AdminResult> saveSettings(Map<String, Object?> changes) async {
    try {
      await _client().rpc<Object?>(
        'set_offer_settings',
        params: <String, Object?>{'p': changes},
      ).timeout(timeout);
      return AdminResult.ok;
    } catch (error) {
      debugPrint('set_offer_settings failed: $error');
      return adminResultFromError(error);
    }
  }

  /// Calls `erase_customer`. An error's message is the code (`not_found`, ...);
  /// no Postgres answer means nothing changed.
  Future<(EraseResult, Map<String, dynamic>?)> _erase(
    String e164, {
    required bool confirm,
  }) async {
    try {
      final Object? answer = await _client()
          .rpc<Object?>(
            'erase_customer',
            params: <String, Object?>{'p_phone': e164, 'p_confirm': confirm},
          )
          .timeout(timeout);
      return answer is Map<String, dynamic>
          ? (EraseResult.ok, answer)
          : (EraseResult.failed, null);
    } on PostgrestException catch (error) {
      return (eraseResultFromCode(error.message), null);
    } catch (error) {
      debugPrint('erase_customer failed: $error');
      return (EraseResult.failed, null);
    }
  }

  @override
  Future<ErasePreviewAnswer> preview(String e164) async {
    final (EraseResult result, Map<String, dynamic>? row) =
        await _erase(e164, confirm: false);
    if (result != EraseResult.ok || row == null || row['preview'] != true) {
      return ErasePreviewAnswer(
        result == EraseResult.ok ? EraseResult.failed : result,
      );
    }
    return ErasePreviewAnswer(EraseResult.ok, erasePreviewFrom(row));
  }

  @override
  Future<EraseResult> erase(String e164) async {
    final (EraseResult result, Map<String, dynamic>? row) =
        await _erase(e164, confirm: true);
    if (result != EraseResult.ok) return result;
    return row?['ok'] == true ? EraseResult.ok : EraseResult.failed;
  }
}

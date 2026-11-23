import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/premium_home/domain/event_log.dart';
import 'supabase_service.dart';

/// Sends event batches to `public.app_events`. The server sets who and when.
/// Until the Q5 migration is applied the insert fails and events are dropped.
/// [allowed] is the analytics switch, checked once more right before the
/// network call because the session await below can outlast a tap on the switch.
EventSink supabaseEventSink({
  SupabaseClient Function()? client,
  bool Function()? allowed,
}) {
  final SupabaseClient Function() resolve =
      client ?? (() => SupabaseService.client);
  return (List<Map<String, Object>> rows) async {
    try {
      if (allowed != null && !allowed()) return true;
      if (!await SupabaseService.ensureSession()) return false;
      if (allowed != null && !allowed()) return true;
      await resolve().from('app_events').insert(rows);
      return true;
    } catch (error) {
      debugPrint('events not sent: $error');
      return false;
    }
  };
}

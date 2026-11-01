import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/premium_home/domain/event_log.dart';
import 'supabase_service.dart';

/// Sends event batches to `public.app_events`. The server sets who and when.
/// Until the Q5 migration is applied the insert fails and events are dropped.
EventSink supabaseEventSink({SupabaseClient Function()? client}) {
  final SupabaseClient Function() resolve =
      client ?? (() => SupabaseService.client);
  return (List<Map<String, Object>> rows) async {
    try {
      if (!await SupabaseService.ensureSession()) return false;
      await resolve().from('app_events').insert(rows);
      return true;
    } catch (error) {
      debugPrint('events not sent: $error');
      return false;
    }
  };
}

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/kiosk/domain/kiosk_session.dart';
import 'supabase_service.dart';

/// A fresh anonymous guest per customer. Their order stays on the server for
/// the cashier; only this tablet forgets it.
final class SupabaseKioskSession implements KioskSession {
  @override
  Future<void> reset() async {
    try {
      await SupabaseService.client.auth.signOut(scope: SignOutScope.local);
      await SupabaseService.ensureSession();
    } catch (error) {
      debugPrint('kiosk session reset failed: $error');
    }
  }
}

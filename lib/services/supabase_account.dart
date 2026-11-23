import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/account/domain/account_deletion.dart';
import 'supabase_service.dart';

/// Deletes the signed-in account through `delete_my_account` (Module 16 D1).
///
/// The three steps are injectable so a test can prove the one rule that
/// matters: the local session is touched only after the server said ok.
final class SupabaseAccountDeleter implements AccountDeleter {
  /// Creates the deleter. By default each step uses the live Supabase client,
  /// resolved on each call.
  SupabaseAccountDeleter({
    Future<Object?> Function()? callDelete,
    Future<void> Function()? signOutLocal,
    Future<bool> Function()? ensureSession,
    this.wipeDevice,
    this.timeout = const Duration(seconds: 20),
  })  : _callDelete = callDelete ?? _liveDelete,
        _signOutLocal = signOutLocal ?? _liveSignOut,
        _ensureSession = ensureSession ?? SupabaseService.ensureSession;

  static Future<Object?> _liveDelete() =>
      SupabaseService.client.rpc<Object?>('delete_my_account');

  // Local scope only: the auth user is gone, so a server sign-out would fail.
  static Future<void> _liveSignOut() =>
      SupabaseService.client.auth.signOut(scope: SignOutScope.local);

  final Future<Object?> Function() _callDelete;
  final Future<void> Function() _signOutLocal;
  final Future<bool> Function() _ensureSession;

  /// Forgets what this phone kept about the account (the remembered delivery
  /// phone). Runs only after the server said ok.
  final Future<void> Function()? wipeDevice;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  @override
  Future<DeleteOutcome> deleteMyAccount() async {
    // Never touch the local session unless the server says {"ok": true}.
    try {
      if (!await _ensureSession()) return DeleteOutcome.failed;
      final Object? answer = await _callDelete().timeout(timeout);
      if (!(answer is Map && answer['ok'] == true)) return DeleteOutcome.failed;
    } on PostgrestException catch (error) {
      // The exception message is the code (`active_order`, ...). Never `details`.
      final DeleteOutcome outcome = deleteOutcomeFromCode(error.message);
      if (outcome != DeleteOutcome.deleted) return outcome;
    } catch (error) {
      debugPrint('delete_my_account failed: $error');
      return DeleteOutcome.failed;
    }
    return _startFreshGuest();
  }

  Future<DeleteOutcome> _startFreshGuest() async {
    try {
      await wipeDevice?.call();
    } catch (error) {
      debugPrint('device wipe failed: $error');
    }
    try {
      await _signOutLocal();
    } catch (error) {
      debugPrint('local sign-out failed: $error');
    }
    // A failure here is fine: the next call that needs a session signs in.
    await _ensureSession();
    return DeleteOutcome.deleted;
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/offers/domain/offers.dart';
import 'offers_wire.dart';
import 'supabase_service.dart';

/// A guest's offers, through the Module 14 functions.
final class SupabaseOffers implements OffersGateway {
  /// Creates the gateway. The client is resolved on each call, not captured.
  SupabaseOffers({
    SupabaseClient Function()? client,
    Future<bool> Function()? ensureSession,
    this.timeout = const Duration(seconds: 15),
  })  : _client = client ?? (() => SupabaseService.client),
        _ensureSession = ensureSession ?? SupabaseService.ensureSession;

  final SupabaseClient Function() _client;
  final Future<bool> Function() _ensureSession;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  Future<Object?> _call(String fn, [Map<String, Object?>? params]) async {
    if (!await _ensureSession()) return null;
    try {
      return await _client().rpc<Object?>(fn, params: params).timeout(timeout);
    } catch (error) {
      debugPrint('$fn failed: $error');
      return null;
    }
  }

  @override
  Future<OffersSnapshot?> load() async => switch (await _call('my_offers')) {
        final Map<String, dynamic> row => offersFrom(row),
        _ => null,
      };

  @override
  Future<CouponCheck?> checkCoupon(String code) async =>
      switch (await _call('check_coupon', <String, Object?>{'p_code': code})) {
        final Map<String, dynamic> row => couponCheckFrom(row),
        _ => null,
      };

  @override
  Future<bool> pause() async => await _call('pause_my_plan') != null;

  @override
  Future<bool> resume() async => await _call('resume_my_plan') != null;

  @override
  Future<Referral?> referral() async => switch (await _call('my_referral')) {
        final Map<String, dynamic> row => referralFrom(row),
        _ => null,
      };

  @override
  Future<MemberPerks?> claimPerks() async =>
      switch (await _call('claim_member_perks')) {
        final Map<String, dynamic> row => memberPerksFrom(row),
        _ => null,
      };
}

/// Proves a phone with Supabase's SMS codes (OTP).
///
/// A new number upgrades the anonymous account in place, so the guest keeps
/// their orders. A number that already has an account (a reinstall) can't join
/// this one, so the code signs in to that account instead: the code is what
/// proves ownership, and the old anonymous orders stay behind on their own
/// account rather than being merged by anything a phone could claim.
final class SupabasePhoneVerifier implements PhoneVerifier {
  /// Creates the verifier. The auth client is resolved on each call.
  SupabasePhoneVerifier({
    GoTrueClient Function()? auth,
    Future<bool> Function()? ensureSession,
    this.timeout = const Duration(seconds: 20),
  })  : _auth = auth ?? (() => SupabaseService.client.auth),
        _ensureSession = ensureSession ?? SupabaseService.ensureSession;

  final GoTrueClient Function() _auth;
  final Future<bool> Function() _ensureSession;

  /// How long to wait before treating the server as unreachable.
  final Duration timeout;

  String? _phone;
  PhoneChallenge? _challenge;

  /// Which kind of code is outstanding, or null.
  PhoneChallenge? get challenge => _challenge;

  @override
  Future<PhoneCodeRequest> requestCode(String e164) async {
    if (!await _ensureSession()) return PhoneCodeRequest.failed;
    try {
      await _auth().updateUser(UserAttributes(phone: e164)).timeout(timeout);
      _phone = e164;
      _challenge = PhoneChallenge.upgrading;
      return PhoneCodeRequest.sent;
    } on AuthException catch (error) {
      if (error.code != 'phone_exists') return codeRequestFromError(error.code);
    } catch (error) {
      debugPrint('Phone code failed: $error');
      return PhoneCodeRequest.failed;
    }
    try {
      await _auth()
          .signInWithOtp(phone: e164, shouldCreateUser: false)
          .timeout(timeout);
      _phone = e164;
      _challenge = PhoneChallenge.signingIn;
      return PhoneCodeRequest.sent;
    } on AuthException catch (error) {
      return codeRequestFromError(error.code);
    } catch (error) {
      debugPrint('Phone sign-in code failed: $error');
      return PhoneCodeRequest.failed;
    }
  }

  @override
  Future<PhoneCodeResult> submitCode(String code) async {
    final String? phone = _phone;
    final PhoneChallenge? challenge = _challenge;
    if (phone == null || challenge == null) return PhoneCodeResult.failed;
    try {
      await _auth()
          .verifyOTP(
            phone: phone,
            token: code.trim(),
            type: otpTypeFor(challenge),
          )
          .timeout(timeout);
      _phone = null;
      _challenge = null;
      return PhoneCodeResult.verified;
    } on AuthException catch (error) {
      return codeResultFromError(error.code);
    } catch (error) {
      debugPrint('Phone code check failed: $error');
      return PhoneCodeResult.failed;
    }
  }
}

/// The OTP type a [challenge]'s code must be checked with. Getting this wrong
/// makes every correct code fail.
OtpType otpTypeFor(PhoneChallenge challenge) => switch (challenge) {
      PhoneChallenge.upgrading => OtpType.phoneChange,
      PhoneChallenge.signingIn => OtpType.sms,
    };

/// What a failed code request means, by Supabase's error code.
PhoneCodeRequest codeRequestFromError(String? code) => switch (code) {
      'over_sms_send_rate_limit' ||
      'over_request_rate_limit' =>
        PhoneCodeRequest.rateLimited,
      'validation_failed' ||
      'sms_send_failed' =>
        PhoneCodeRequest.invalidNumber,
      _ => PhoneCodeRequest.failed,
    };

/// What a failed code check means, by Supabase's error code.
PhoneCodeResult codeResultFromError(String? code) => switch (code) {
      'otp_expired' || 'invalid_credentials' => PhoneCodeResult.wrongCode,
      _ => PhoneCodeResult.failed,
    };

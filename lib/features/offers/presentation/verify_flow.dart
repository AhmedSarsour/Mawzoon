import 'package:flutter/widgets.dart';

import '../../../core/localization/localized_text.dart';
import '../domain/offers.dart';
import 'offers_scope.dart';
import 'phone_verify_sheet.dart';

/// Proves the guest's phone, then claims their welcome deal and stamp card and
/// refreshes the offers, so the reward is there the moment the sheet closes.
///
/// Returns the proven number, or null if they backed out, it didn't work, or
/// phone proof isn't available here.
Future<String?> verifyPhoneAndClaim(
  BuildContext context, {
  required LocalizedText reason,
}) async {
  final OffersScope? scope = OffersScope.peek(context);
  final PhoneVerifier? verifier = scope?.verifier;
  if (scope == null || verifier == null) return null;
  final String? phone = await showPhoneVerifySheet(
    context,
    verifier: verifier,
    reason: reason,
  );
  if (phone == null) return null;
  // Claim first: it refreshes the snapshot itself when the server answers.
  final bool claimed = await scope.controller.claimPerks() != null;
  if (!claimed) await scope.controller.load();
  return phone;
}

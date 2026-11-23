import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/offers_controller.dart';
import '../domain/deal_copy.dart';
import '../domain/offer_rules.dart';
import '../domain/offers.dart';
import 'deals_screen.dart';
import 'offers_scope.dart';

/// Opens the deals screen and hands home why it closed.
Future<void> openDeals(
  BuildContext context, {
  required ValueChanged<DealsExit> onExit,
  bool canBundle = true,
}) async {
  final DealsExit? exit = await Navigator.of(context).push<DealsExit>(
    MaterialPageRoute<DealsExit>(
      builder: (BuildContext context) => DealsScreen(canBundle: canBundle),
    ),
  );
  if (exit != null) onExit(exit);
}

/// The deals pill and the account button for a home's top bar.
///
/// Empty where there is no server (kiosk, previews) or before the server has
/// ever answered: offers never get in the way of ordering.
class DealsAccountActions extends StatelessWidget {
  /// Creates the pair. [onDealsExit] hears why the deals screen closed;
  /// [onAccount] opens the account sheet. [canBundle] is off where the cart
  /// can't take a second plate.
  const DealsAccountActions({
    required this.onDealsExit,
    required this.onAccount,
    this.canBundle = true,
    super.key,
  });

  /// Called with how the deals screen closed (null if it was just backed out).
  final ValueChanged<DealsExit> onDealsExit;

  /// Opens the account sheet.
  final VoidCallback onAccount;

  /// Whether the Duo/Family tiles open the cart.
  final bool canBundle;

  @override
  Widget build(BuildContext context) {
    final OffersScope? scope = OffersScope.maybeOf(context);
    final OffersSnapshot? snap = scope?.controller.snapshot;
    final DateTime? now = scope?.controller.serverNow;
    if (scope == null || snap == null || now == null) {
      return const SizedBox.shrink();
    }
    final bool ar = context.appLanguage == AppLanguage.arabic;
    // Only rewards that exist on the server count. An unclaimed welcome never
    // does: promising a number that then isn't there is how trust is lost.
    final int ready = usableRewards(snap, now).length;
    final String label = ar ? 'عروض' : 'Deals';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _DealsPill(
          label: label,
          ready: ready,
          onTap: () => openDeals(
            context,
            onExit: onDealsExit,
            canBundle: canBundle,
          ),
        ),
        SizedBox(width: context.space.tight),
        _AccountButton(signedIn: snap.phoneVerified, onTap: onAccount),
      ],
    );
  }
}

class _DealsPill extends StatelessWidget {
  const _DealsPill({
    required this.label,
    required this.ready,
    required this.onTap,
  });

  final String label;
  final int ready;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String spoken = ready == 0
        ? label
        : ar
            ? '$label، $ready جاهزة'
            : '$label, $ready ready';
    return TactileFeedbackWell(
      onPressed: onTap,
      semanticLabel: spoken,
      child: Container(
        key: const ValueKey<String>('deals.pill'),
        constraints: BoxConstraints(minHeight: context.space.thumbTarget),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.base,
        ),
        decoration: BoxDecoration(
          borderRadius: context.space.pillRadius,
          border:
              Border.all(color: context.colors.ember.withValues(alpha: 0.55)),
          color: context.colors.ember.withValues(alpha: 0.14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.local_offer_outlined,
              size: 16,
              color: context.colors.ember,
            ),
            SizedBox(width: context.space.tight),
            MawzoonText(
              label,
              style: context.type.capsuleLabel,
              color: context.colors.ink,
            ),
            if (ready > 0) ...<Widget>[
              SizedBox(width: context.space.tight),
              Container(
                key: const ValueKey<String>('deals.badge'),
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.rectangle,
                  borderRadius: BorderRadius.circular(9),
                  color: context.colors.ember,
                ),
                // A count, not a pulse: the badge never animates.
                child: Text(
                  '$ready',
                  style: context.type.caption.copyWith(
                    color: context.colors.onEmber,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.signedIn, required this.onTap});

  final bool signedIn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    return TactileFeedbackWell(
      onPressed: onTap,
      semanticLabel: ar ? 'حسابي' : 'My account',
      child: Container(
        key: const ValueKey<String>('account.button'),
        width: context.space.thumbTarget,
        height: context.space.thumbTarget,
        alignment: Alignment.center,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: signedIn ? context.colors.structureElevated : null,
            border: Border.all(color: context.colors.hairline),
          ),
          // Signed out is an outline: an invitation, not a status.
          child: Icon(
            signedIn ? Icons.person_rounded : Icons.person_outline_rounded,
            size: 18,
            color: signedIn ? context.colors.ink : context.colors.inkSoft,
          ),
        ),
      ),
    );
  }
}

/// One small line under the order button for a guest with no proven phone:
/// what confirming a number is worth. Tapping it opens the deals screen.
/// Hidden once signed in, offline-unknown, or when the welcome is off.
class WelcomeMicroLine extends StatelessWidget {
  /// Creates the line. [onTap] opens the deals screen.
  const WelcomeMicroLine({required this.onTap, super.key});

  /// Opens the deals screen.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final OffersController? offers = OffersScope.maybeOf(context)?.controller;
    final OffersSnapshot? snap = offers?.snapshot;
    final OfferPrograms? programs = snap?.programs;
    if (snap == null ||
        snap.phoneVerified ||
        programs == null ||
        !programs.welcomeOn) {
      return const SizedBox.shrink();
    }
    final String line = welcomeMicroLine(programs, context.appLanguage);
    return TactileFeedbackWell(
      onPressed: onTap,
      semanticLabel: line,
      child: Container(
        key: const ValueKey<String>('deals.micro'),
        constraints: BoxConstraints(minHeight: context.space.thumbTarget),
        alignment: Alignment.center,
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.screenGutter,
        ),
        child: MawzoonText(
          line,
          style: context.type.caption,
          color: context.colors.inkSoft,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

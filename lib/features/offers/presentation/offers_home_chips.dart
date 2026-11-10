import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/offers_controller.dart';
import '../domain/offer_copy.dart';
import '../domain/offers.dart';
import 'early_access.dart';
import 'invite_screen.dart';
import 'my_plan_screen.dart';
import 'offers_scope.dart';
import 'plans_screen.dart';

/// Home's one line about offers: plates left, or a way into the plans, plus
/// the early-access chip when a new dish is open to this guest.
///
/// Empty when the server hasn't answered: the guest simply orders.
class OffersHomeChips extends StatelessWidget {
  /// Creates the row. [onOrderDrop] is told which dish the guest chose to
  /// order from the early-access screen.
  const OffersHomeChips({required this.onOrderDrop, super.key});

  /// Called with the resolved dish when the guest orders it.
  final ValueChanged<DropDish> onOrderDrop;

  @override
  Widget build(BuildContext context) {
    final OffersController? offers = OffersScope.maybeOf(context)?.controller;
    final OffersSnapshot? snap = offers?.snapshot;
    if (offers == null || snap == null) return const SizedBox.shrink();
    final bool sales = OffersScope.maybeOf(context)?.planSales ?? false;
    // Asking makes the invitation code, and only for a proven phone. The ask
    // happens once per run, after this frame.
    if (snap.phoneVerified && offers.referral == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        offers.ensureReferral();
      });
    }
    final Referral? invite = offers.referral;
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final bool holds = snap.membership != null || snap.credits > 0;
    final String label = !holds
        ? (ar ? 'خطط وعروض' : 'Plans & offers')
        : offers.paused
            ? (ar ? 'خطتك متوقفة مؤقتًا' : 'Your plan is paused')
            : snap.credits > 0
                ? (ar
                    ? 'بقي لك ${platesCounted(snap.credits, language)}'
                    : '${platesCounted(snap.credits, language)} left')
                : (ar ? 'خطتي' : 'My plan');
    // With plan sales closed there is nothing to browse: a guest who holds no
    // plan sees no plans chip. Members keep theirs.
    final bool showPlans = holds || sales;
    final List<DropDish> early = <DropDish>[
      for (final DishDrop drop in offers.earlyAccess)
        if (resolveDrop(drop) case final DropDish d) d,
    ];
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.space.screenGutter,
        vertical: context.space.tight,
      ),
      child: Wrap(
        spacing: context.space.snug,
        runSpacing: context.space.snug,
        children: <Widget>[
          if (showPlans)
            _Chip(
            label: label,
            icon: holds
                ? Icons.confirmation_number_outlined
                : Icons.local_offer_outlined,
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext context) =>
                    holds ? const MyPlanScreen() : const PlansScreen(),
              ),
            ),
          ),
          if (invite is ReferralOpen)
            _Chip(
              label: ar ? 'ادعُ صديقًا' : 'Invite a friend',
              icon: Icons.card_giftcard_rounded,
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) =>
                      InviteScreen(referral: invite),
                ),
              ),
            ),
          if (early.isNotEmpty)
            EarlyAccessChip(
              onTap: () async {
                final bool? order = await Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (BuildContext context) =>
                        EarlyAccessScreen(dish: early.first),
                  ),
                );
                if (order == true) onOrderDrop(early.first);
              },
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onTap,
        semanticLabel: label,
        child: Container(
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.base,
          ),
          decoration: BoxDecoration(
            borderRadius: context.space.pillRadius,
            border: Border.all(color: context.colors.hairline),
            color: context.colors.structure,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 16, color: context.colors.ember),
              SizedBox(width: context.space.snug),
              MawzoonText(
                label,
                style: context.type.capsuleLabel,
                color: context.colors.ink,
              ),
            ],
          ),
        ),
      );
}

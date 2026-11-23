import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/theme/mawzoon_colors.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/offers_controller.dart';
import '../domain/deal_copy.dart';
import '../domain/offer_copy.dart';
import '../domain/offer_rules.dart';
import '../domain/offers.dart';
import 'early_access.dart';
import 'invite_screen.dart';
import 'my_plan_screen.dart';
import 'offers_scope.dart';
import 'plans_screen.dart';
import 'stamp_card.dart';
import 'verify_flow.dart';

/// Why the deals screen closed.
enum DealsExitKind {
  /// "Order with it now": back to home, where checkout applies the reward.
  orderNow,

  /// Duo or Family: open the cart so the next plate can be added.
  bundle,

  /// The guest chose to order an early-access dish.
  orderDrop,
}

/// What the deals screen hands back to home.
final class DealsExit {
  /// Creates the exit.
  const DealsExit(this.kind, {this.drop});

  /// Why it closed.
  final DealsExitKind kind;

  /// The dish, for [DealsExitKind.orderDrop].
  final DropDish? drop;
}

/// Every deal in one place, ordered by "can use it now": rewards, the stamp
/// card, an invitation, Duo and Family. Signed out, it shows what signing in
/// gives (the welcome gift, the stamp card) with the one button "confirm my
/// number". Never blocks ordering: it is a screen to read, not a gate.
class DealsScreen extends StatefulWidget {
  /// Creates the screen. [canBundle] is off where the cart can't take a
  /// second plate (the builder home).
  const DealsScreen({this.canBundle = true, super.key});

  /// Whether the Duo/Family tiles open the cart.
  final bool canBundle;

  @override
  State<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends State<DealsScreen> {
  /// What the server said about the welcome the moment this guest confirmed
  /// their number on this screen. Null until then.
  WelcomeState? _justVerified;

  Future<void> _verify() async {
    final String? phone = await verifyPhoneAndClaim(
      context,
      reason: const LocalizedText(
        ar: 'نتحقق أنه طلبك الأول ونحفظ أختامك وهداياك مع رقمك',
        en: 'We check it is your first order and keep your stamps and gifts '
            'with your number',
      ),
    );
    if (phone == null || !mounted) return;
    final MemberPerks? perks = OffersScope.peek(context)?.controller.perks;
    setState(() => _justVerified = perks is PerksOpen ? perks.welcome : null);
  }

  @override
  Widget build(BuildContext context) {
    final OffersScope? scope = OffersScope.maybeOf(context);
    final OffersController? offers = scope?.controller;
    final OffersSnapshot? snap = offers?.snapshot;
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final DateTime? now = offers?.serverNow;

    Widget buildBody() {
      if (scope == null || offers == null || snap == null || now == null) {
        return _Empty(
          text: t(
            'لا نستطيع عرض العروض الآن. يمكنك الطلب بالسعر المعتاد',
            "Can't show deals right now. You can still order as usual",
          ),
        );
      }
      return _content(context, scope, offers, snap, now);
    }

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: MawzoonText(
          t('العروض', 'Deals'),
          style: context.type.sectionTitle,
        ),
      ),
      body: SafeArea(
        // The offline note and the greyed button follow the connection.
        child: scope?.online == null
            ? buildBody()
            : ValueListenableBuilder<bool>(
                valueListenable: scope!.online!,
                builder: (BuildContext context, bool up, Widget? child) =>
                    buildBody(),
              ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    OffersScope scope,
    OffersController offers,
    OffersSnapshot snap,
    DateTime now,
  ) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfferPrograms? programs = snap.programs;
    final bool signedIn = snap.phoneVerified;
    final List<OfferReward> rewards = usableRewards(snap, now);
    final LoyaltyCard? card = snap.loyalty;
    final bool holds = snap.membership != null || snap.credits > 0;
    final bool showPlans = holds || scope.planSales;
    final Referral? invite = offers.referral;
    final List<DropDish> early = <DropDish>[
      for (final DishDrop drop in offers.earlyAccess)
        if (resolveDrop(drop) case final DropDish d) d,
    ];
    final bool online = scope.online?.value ?? true;
    final WelcomeState? result = _justVerified;
    final String? resultNote =
        result == null ? null : welcomeResult(result)?.resolve(language);

    // Ask for the invitation code once (only makes it for a proven phone).
    if (signedIn && invite == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        offers.ensureReferral();
      });
    }

    final List<Widget> cards = <Widget>[
      if (!signedIn) ...<Widget>[
        if (programs != null && programs.welcomeOn)
          _DealCard(
            key: const ValueKey<String>('deals.welcome'),
            lit: true,
            kicker: t(
                'هدية الترحيب · للزبائن الجدد', 'Welcome gift · new customers'),
            big: ar
                ? 'أول طلب بخصم ${ltr(shekels(programs.welcome, language))}'
                : 'Your first order, ${shekels(programs.welcome, language)} off',
            body: '${welcomeValidity(programs, language)}. '
                '${t('تأكيد رقمك يتحقق أنه طلبك الأول.', 'Confirming your number checks it is your first order.')}',
            actionLabel: t('أكّد رقمي', 'Confirm my number'),
            onAction: online && scope.verifier != null ? _verify : null,
            note: online
                ? null
                : t(
                    'تعذّر الاتصال. يمكنك الطلب الآن بالسعر الكامل',
                    "Couldn't connect. You can still order now at full price",
                  ),
          )
        else if (scope.verifier != null)
          _DealCard(
            key: const ValueKey<String>('deals.signin'),
            lit: true,
            kicker: t('حسابي', 'My account'),
            big: t('احفظ أختامك وهداياك', 'Keep your stamps and gifts'),
            body: t(
              'أكّد رقمك مرة واحدة وتبقى معك حتى لو غيّرت هاتفك.',
              'Confirm your number once and they stay with you if you change phones.',
            ),
            actionLabel: t('أكّد رقمي', 'Confirm my number'),
            onAction: online ? _verify : null,
          ),
        if (programs != null && programs.stampsOn)
          _StampDealCard(
            key: const ValueKey<String>('deals.stamps'),
            kicker: t('بطاقة الأختام', 'Stamp card'),
            stamps: programs.stampSignupBonus,
            target: programs.stampTarget,
            ghost: true,
            line: stampPromise(programs, language),
          ),
      ] else ...<Widget>[
        if (resultNote != null)
          _DealCard(
            key: const ValueKey<String>('deals.result'),
            kicker: t('هدية الترحيب', 'Welcome gift'),
            big: resultNote,
            bigSize: 17,
          ),
        for (final OfferReward r in rewards)
          _RewardDealCard(reward: r, now: now),
        if (card != null && card.target > 0)
          _StampDealCard(
            key: const ValueKey<String>('deals.stamps'),
            kicker: ar
                ? 'بطاقة الأختام · ${card.stamps} من ${card.target}'
                : 'Stamp card · ${card.stamps} of ${card.target}',
            stamps: card.stamps,
            target: card.target,
            line: stampProgress(card, language),
          ),
        if (invite is ReferralOpen)
          _DealCard(
            key: const ValueKey<String>('deals.invite'),
            kicker: t('ادعُ صديقًا', 'Invite a friend'),
            body: ar
                ? 'صديقك يأخذ ${ltr(shekels(invite.friend, language))} خصمًا، '
                    'وأنت تأخذ ${ltr(shekels(invite.reward, language))} بعد أول طلب له.'
                : 'Your friend gets ${shekels(invite.friend, language)} off, '
                    'and you get ${shekels(invite.reward, language)} after their first order.',
            actionLabel: t('شارك رمزك', 'Share your code'),
            quiet: true,
            onAction: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext context) =>
                    InviteScreen(referral: invite),
              ),
            ),
          ),
      ],
      if (snap.bundles != null)
        _BundleTiles(
          bundles: snap.bundles!,
          canBundle: widget.canBundle,
          onPick: () => Navigator.of(context).pop(
            const DealsExit(DealsExitKind.bundle),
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
            if (order == true && context.mounted) {
              Navigator.of(context).pop(
                DealsExit(DealsExitKind.orderDrop, drop: early.first),
              );
            }
          },
        ),
      if (showPlans)
        _LinkRow(
          label: holds
              ? t('خطتي', 'My plan')
              : t('خطط وعروض شهرية', 'Monthly plans'),
          icon: Icons.confirmation_number_outlined,
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (BuildContext context) =>
                  holds ? const MyPlanScreen() : const PlansScreen(),
            ),
          ),
        ),
    ];
    return ListView.separated(
      padding: EdgeInsetsDirectional.all(context.space.screenGutter),
      itemCount: cards.length,
      separatorBuilder: (BuildContext context, int i) =>
          SizedBox(height: context.space.snug + context.space.micro),
      itemBuilder: (BuildContext context, int i) => cards[i],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: EdgeInsetsDirectional.all(context.space.section),
          child: MawzoonText(
            text,
            style: context.type.body,
            color: context.colors.inkSoft,
            textAlign: TextAlign.center,
          ),
        ),
      );
}

/// A card on the deals screen. [lit] tints it with ember: the one thing to do.
class _DealCard extends StatelessWidget {
  const _DealCard({
    required this.kicker,
    this.big,
    this.bigSize = 22,
    this.body,
    this.actionLabel,
    this.onAction,
    this.lit = false,
    this.quiet = false,
    this.note,
    this.child,
    super.key,
  });

  final String kicker;
  final String? big;
  final double bigSize;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool lit;
  final bool quiet;
  final String? note;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final MawzoonColors c = context.colors;
    return Container(
      padding: EdgeInsetsDirectional.all(context.space.base),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: lit ? c.ember.withValues(alpha: 0.4) : c.hairline,
        ),
        color: lit ? null : c.structure,
        gradient: lit
            ? LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: <Color>[c.ember.withValues(alpha: 0.2), c.structure],
                stops: const <double>[0, 0.7],
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            kicker,
            style: context.type.caption,
            color: c.inkSoft,
          ),
          if (big != null) ...<Widget>[
            SizedBox(height: context.space.micro),
            MawzoonText(
              big!,
              style: context.type.display.copyWith(fontSize: bigSize),
            ),
          ],
          if (body != null) ...<Widget>[
            SizedBox(height: context.space.tight),
            MawzoonText(body!, style: context.type.body, color: c.inkSoft),
          ],
          if (child != null) ...<Widget>[
            SizedBox(height: context.space.snug),
            child!,
          ],
          if (actionLabel != null) ...<Widget>[
            SizedBox(height: context.space.snug),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _SmallButton(
                label: actionLabel!,
                onPressed: onAction,
                quiet: quiet,
              ),
            ),
          ],
          if (note != null) ...<Widget>[
            SizedBox(height: context.space.tight),
            MawzoonText(note!, style: context.type.caption, color: c.ember),
          ],
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.onPressed,
    required this.quiet,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final MawzoonColors c = context.colors;
    final bool on = onPressed != null;
    return TactileFeedbackWell(
      onPressed: onPressed,
      enabled: on,
      semanticLabel: label,
      child: Container(
        constraints: BoxConstraints(minHeight: context.space.thumbTarget),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.comfortable,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: context.space.pillRadius,
          color: !on
              ? c.structure
              : quiet
                  ? c.structureElevated
                  : c.ember,
          border: on && !quiet ? null : Border.all(color: c.hairline),
        ),
        child: MawzoonText(
          label,
          style: context.type.buttonLabel,
          color: !on
              ? c.inkFaint
              : quiet
                  ? c.ink
                  : c.onEmber,
        ),
      ),
    );
  }
}

class _StampDealCard extends StatelessWidget {
  const _StampDealCard({
    required this.kicker,
    required this.stamps,
    required this.target,
    required this.line,
    this.ghost = false,
    super.key,
  });

  final String kicker;
  final int stamps;
  final int target;
  final String line;
  final bool ghost;

  @override
  Widget build(BuildContext context) => _DealCard(
        kicker: kicker,
        body: line,
        child: StampGrid(stamps: stamps, target: target, ghost: ghost),
      );
}

/// A reward the guest holds. Welcome and stamp rewards apply themselves at
/// checkout, so the button only takes them back to ordering.
class _RewardDealCard extends StatelessWidget {
  const _RewardDealCard({required this.reward, required this.now});

  final OfferReward reward;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final String worth = ar
        ? 'خصم ${ltr(shekels(reward.value, language))}'
        : '${shekels(reward.value, language)} off';
    final bool auto =
        reward.kind == RewardKind.welcome || reward.kind == RewardKind.stamp;
    final String kicker = switch (reward.kind) {
      RewardKind.welcome => t('هدية الترحيب · جاهزة', 'Welcome gift · ready'),
      RewardKind.stamp =>
        t('طبقك المجاني · من الأختام', 'Your free plate · from stamps'),
      RewardKind.referral => t('مكافأة دعوة صديق', 'Friend invite reward'),
      RewardKind.other => t('مكافأة', 'Reward'),
    };
    final DateTime? ends = reward.endsAt;
    final String until = ends == null
        ? ''
        : ' ${t('صالحة حتى', 'Valid until')} ${dayMonth(ends, language)}.';
    final String how = auto
        ? t('تُطبَّق تلقائيًا في سلتك.', 'Applied to your cart automatically.')
        : t('تظهر في صفحة الدفع، تستخدمها بضغطة.',
            'Shows at checkout, one tap to use.');
    return _DealCard(
      key: ValueKey<String>('deals.reward.${reward.code}'),
      lit: true,
      kicker: kicker,
      big: worth,
      body: '$how$until',
      actionLabel: t('اطلب به الآن', 'Order with it now'),
      onAction: () => Navigator.of(context).pop(
        const DealsExit(DealsExitKind.orderNow),
      ),
    );
  }
}

class _BundleTiles extends StatelessWidget {
  const _BundleTiles({
    required this.bundles,
    required this.canBundle,
    required this.onPick,
  });

  final BundlePrices bundles;
  final bool canBundle;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    String fig(Money m) =>
        ar ? ltr(shekels(m, language)) : shekels(m, language);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: _Mini(
              key: const ValueKey<String>('deals.duo'),
              title: t('طبقان بـ ${fig(bundles.duo)}',
                  'Two plates for ${fig(bundles.duo)}'),
              sub: t('اطلب لشخصين', 'Order for two'),
              onTap: canBundle ? onPick : null,
            ),
          ),
          SizedBox(width: context.space.snug),
          Expanded(
            child: _Mini(
              key: const ValueKey<String>('deals.family'),
              title: t('4 أطباق بـ ${fig(bundles.family)}',
                  'Four plates for ${fig(bundles.family)}'),
              sub: t('اطلب للعائلة', 'Order for the family'),
              onTap: canBundle ? onPick : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({
    required this.title,
    required this.sub,
    required this.onTap,
    super.key,
  });

  final String title;
  final String sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final MawzoonColors c = context.colors;
    return TactileFeedbackWell(
      onPressed: onTap,
      enabled: onTap != null,
      semanticLabel: '$title. $sub',
      child: Container(
        constraints: BoxConstraints(minHeight: context.space.thumbTarget),
        padding: EdgeInsetsDirectional.all(context.space.base),
        decoration: BoxDecoration(
          color: c.structure,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MawzoonText(title, style: context.type.capsuleLabel),
            SizedBox(height: context.space.micro),
            MawzoonText(
              sub,
              style: context.type.caption,
              color: c.inkSoft,
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow(
      {required this.label, required this.icon, required this.onTap});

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
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 18, color: context.colors.ember),
              SizedBox(width: context.space.snug),
              Expanded(
                child: MawzoonText(label, style: context.type.capsuleLabel),
              ),
              Icon(
                Icons.chevron_left_rounded,
                color: context.colors.inkSoft,
                textDirection: Directionality.of(context),
              ),
            ],
          ),
        ),
      );
}

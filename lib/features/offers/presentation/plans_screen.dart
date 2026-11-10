import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../cart_checkout/domain/order_draft.dart';
import '../../cart_checkout/domain/guest_phone.dart';
import '../application/offers_controller.dart';
import '../domain/offer_copy.dart';
import '../domain/offer_rules.dart';
import '../domain/offers.dart';
import 'offer_widgets.dart';
import 'offers_scope.dart';
import 'phone_verify_sheet.dart';
import 'plan_terms_screen.dart';

/// Placeholder cutouts (real photos replace the files, not this list).
const List<String> _planPhotos = <String>[
  'assets/food/components/protein_grilled_salmon.webp',
  'assets/food/components/protein_smoked_entrecote.webp',
  'assets/food/components/protein_marinated_thighs.webp',
  'assets/food/components/protein_kofta_spiced_mince.webp',
];

/// How often the "show this number" step asks the server whether the cashier
/// has sold the plan yet. Lower = the welcome appears sooner, more requests.
const Duration planSalePollEvery = Duration(seconds: 5);

enum _Phase { browse, atCounter, welcome }

/// Pick a plan, prove your phone, show the number at the counter.
///
/// Plans are paid at the counter for now and don't renew by themselves, so
/// joining ends at "show this number to the cashier"; the welcome appears when
/// the server says the sale landed.
class PlansScreen extends StatefulWidget {
  /// Creates the screen.
  const PlansScreen({
    this.poll = planSalePollEvery,
    super.key,
  });

  /// Poll interval for the counter step (injectable for tests).
  final Duration poll;

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  int _index = 0;
  bool _picked = false;
  _Phase _phase = _Phase.browse;
  OffersSnapshot? _before;
  OfferPlan? _chosen;
  String? _phone;
  bool _busy = false;
  LocalizedText? _notice;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _ar => context.appLanguage == AppLanguage.arabic;
  String _t(String ar, String en) => _ar ? ar : en;

  Future<void> _join(OfferPlan plan) async {
    final OffersScope? scope = OffersScope.peek(context);
    final OffersController? offers = scope?.controller;
    final OffersSnapshot? snap = offers?.snapshot;
    if (scope == null || offers == null || snap == null || _busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    String? phone = scope.verifiedPhone?.call();
    if (!snap.phoneVerified) {
      final PhoneVerifier? verifier = scope.verifier;
      if (verifier == null) {
        setState(() {
          _busy = false;
          _notice = const LocalizedText(
            ar: 'التسجيل غير متاح الآن. جرّب لاحقًا',
            en: "Joining isn't available right now. Try later",
          );
        });
        return;
      }
      phone = await showPhoneVerifySheet(
        context,
        verifier: verifier,
        reason: const LocalizedText(
          ar: 'نؤكد رقمك مرة واحدة حتى تبقى خطتك معك حتى لو غيّرت هاتفك',
          en: 'We confirm your number once so your plan stays with you if '
              'you change phones',
        ),
      );
      if (!mounted) return;
      if (phone == null) {
        setState(() => _busy = false);
        return;
      }
      await offers.load();
      if (!mounted) return;
    }
    MawzoonHaptics.medium();
    setState(() {
      _busy = false;
      _before = offers.snapshot ?? snap;
      _chosen = plan;
      _phone = phone;
      _phase = _Phase.atCounter;
    });
    _timer?.cancel();
    _timer = Timer.periodic(widget.poll, (_) => _check());
  }

  Future<void> _check() async {
    final OffersController? offers = OffersScope.peek(context)?.controller;
    final OffersSnapshot? before = _before;
    final OfferPlan? plan = _chosen;
    if (offers == null || before == null || plan == null) return;
    await offers.load();
    final OffersSnapshot? after = offers.snapshot;
    if (!mounted || after == null) return;
    if (joinCompleted(before: before, after: after, plan: plan)) {
      _timer?.cancel();
      MawzoonHaptics.medium();
      setState(() => _phase = _Phase.welcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final OffersScope? scope = OffersScope.maybeOf(context);
    final OffersSnapshot? snap = scope?.controller.snapshot;
    final List<OfferPlan> plans = snap?.plans ?? const <OfferPlan>[];
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            if (snap == null || plans.isEmpty)
              Center(
                child: MawzoonText(
                  _t('العروض غير متاحة الآن', 'Offers are not available now'),
                  style: context.type.sectionTitle,
                  color: context.colors.inkSoft,
                ),
              )
            else
              AnimatedSwitcher(
                duration: reduceMotion(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                child: switch (_phase) {
                  _Phase.browse => _Browse(
                      key: const ValueKey<String>('browse'),
                      plans: plans,
                      selected: _selectedIndex(plans),
                      busy: _busy,
                      notice: _notice,
                      onPick: (int i) => setState(() {
                        _picked = true;
                        _index = i;
                      }),
                      onJoin: (OffersScope.maybeOf(context)?.planSales ?? false)
                          ? _join
                          : null,
                    ),
                  _Phase.atCounter => _AtCounter(
                      key: const ValueKey<String>('counter'),
                      plan: _chosen!,
                      phone: _phone,
                      onBack: () {
                        _timer?.cancel();
                        setState(() => _phase = _Phase.browse);
                      },
                    ),
                  _Phase.welcome => _Welcome(
                      key: const ValueKey<String>('welcome'),
                      plan: _chosen!,
                      snapshot: snap,
                      onDone: () => Navigator.of(context).maybePop(),
                    ),
                },
              ),
            PositionedDirectional(
              top: 4,
              start: 4,
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: _t('إغلاق', 'Close'),
                icon: Icon(
                  Icons.close_rounded,
                  color: context.colors.inkSoft,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The house plan (the first plate plan) until the guest picks one.
  int _selectedIndex(List<OfferPlan> plans) {
    if (_picked) return _index.clamp(0, plans.length - 1);
    final int house =
        plans.indexWhere((OfferPlan p) => !p.isPack && p.plates > 0);
    return house < 0 ? 0 : house;
  }
}

class _Browse extends StatelessWidget {
  const _Browse({
    required this.plans,
    required this.selected,
    required this.busy,
    required this.notice,
    required this.onPick,
    required this.onJoin,
    super.key,
  });

  final List<OfferPlan> plans;
  final int selected;
  final bool busy;
  final LocalizedText? notice;
  final ValueChanged<int> onPick;
  /// Null while plan sales are closed: the plans are information only.
  final ValueChanged<OfferPlan>? onJoin;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final OfferPlan plan = plans[selected];
    final PlanPitch pitch =
        pitchFor(plan, PriceBreakdown.basePlatePrice, language);
    final double artHeight =
        (MediaQuery.sizeOf(context).height * 0.3).clamp(150, 270);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: artHeight,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              GlowOrb(color: context.colors.ember, size: artHeight * 1.15),
              Breathing(
                child: AnimatedSwitcher(
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : OfferMotion.crossFade,
                  child: FoodCutout(
                    _planPhotos[selected % _planPhotos.length],
                    key: ValueKey<int>(selected),
                    height: artHeight * 0.92,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: context.space.comfortable,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  pitch.headline,
                  style: context.type.display.copyWith(fontSize: 26),
                ),
                SizedBox(height: context.space.snug),
                // A Wrap, not a Row: the pack's "(₪43.80 each)" can't fit beside
                // a 44pt price on a narrow phone and must drop to the next line.
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: context.space.snug,
                  children: <Widget>[
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        pitch.price,
                        key: const ValueKey<String>('plan-price'),
                        style: context.type.display.copyWith(
                          fontSize: 44,
                          color: context.colors.ember,
                          height: 1,
                        ),
                      ),
                    ),
                    if (pitch.unit.isNotEmpty)
                      MawzoonText(
                        pitch.unit,
                        style: context.type.body,
                        color: context.colors.inkSoft,
                      ),
                    if (pitch.was != null)
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          pitch.was!,
                          style: context.type.body.copyWith(
                            color: context.colors.inkFaint,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                  ],
                ),
                if (pitch.saves != null)
                  MawzoonText(
                    pitch.saves!,
                    style: context.type.capsuleLabel,
                    color: context.colors.olive,
                  ),
                SizedBox(height: context.space.base),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (int i = 0; i < plans.length; i++) ...<Widget>[
                        if (i > 0) SizedBox(width: context.space.snug),
                        _PlanChip(
                          plan: plans[i],
                          all: plans,
                          selected: i == selected,
                          onTap: () => onPick(i),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: context.space.base),
                for (final String perk in pitch.perks) PerkRow(perk),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            context.space.comfortable,
            context.space.snug,
            context.space.comfortable,
            context.space.base,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (notice != null)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: context.space.snug,
                  ),
                  child: MawzoonText(
                    notice!.resolve(language),
                    style: context.type.caption,
                    color: context.colors.ember,
                    textAlign: TextAlign.center,
                  ),
                ),
              if (onJoin != null)
                ShineCta(
                  label: pitch.cta,
                  busy: busy,
                  onPressed: () => onJoin!(plan),
                )
              else
                MawzoonText(
                  language == AppLanguage.arabic
                      ? 'الاشتراك في الخطط يفتح قريبًا'
                      : 'Plans open soon',
                  key: const ValueKey<String>('plans-closed'),
                  style: context.type.capsuleLabel,
                  color: context.colors.inkSoft,
                  textAlign: TextAlign.center,
                ),
              SizedBox(height: context.space.snug),
              MawzoonText(
                pitch.legal,
                key: const ValueKey<String>('plan-legal'),
                style: context.type.caption,
                color: context.colors.inkSoft,
                textAlign: TextAlign.center,
              ),
              const PlanTermsLink(),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanChip extends StatelessWidget {
  const _PlanChip({
    required this.plan,
    required this.all,
    required this.selected,
    required this.onTap,
  });

  final OfferPlan plan;
  final List<OfferPlan> all;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final String name = chipName(plan, language);
    return TactileFeedbackWell(
      onPressed: onTap,
      selected: selected,
      semanticLabel: name,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        constraints: const BoxConstraints(minWidth: 104, minHeight: 64),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? context.colors.ember.withValues(alpha: 0.16)
              : context.colors.structure,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? context.colors.ember : context.colors.hairline,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            MawzoonText(
              name,
              style: context.type.capsuleLabel,
              color: context.colors.ink,
            ),
            MawzoonText(
              chipNote(plan, all, language),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          ],
        ),
      ),
    );
  }
}

/// Where joining ends for now: show this number to the cashier.
class _AtCounter extends StatelessWidget {
  const _AtCounter({
    required this.plan,
    required this.phone,
    required this.onBack,
    super.key,
  });

  final OfferPlan plan;
  final String? phone;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final String? number = phone == null
        ? null
        : formatIsraeliMobile(israeliMobile(phone!) ?? phone!);
    return Padding(
      padding: EdgeInsetsDirectional.all(context.space.comfortable),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: 56),
          Icon(
            Icons.storefront_outlined,
            size: 56,
            color: context.colors.carb,
          ),
          SizedBox(height: context.space.base),
          MawzoonText(
            t('اعرض هذا الرقم عند الصندوق', 'Show this number at the counter'),
            style: context.type.display.copyWith(fontSize: 26),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: context.space.base),
          Container(
            padding: EdgeInsetsDirectional.all(context.space.comfortable),
            decoration: BoxDecoration(
              color: context.colors.structure,
              borderRadius: BorderRadius.circular(context.space.radiusPlatter),
              border: Border.all(color: context.colors.hairline),
            ),
            child: Column(
              children: <Widget>[
                if (number != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        number,
                        key: const ValueKey<String>('counter-number'),
                        style: context.type.macroFigure.copyWith(
                          fontSize: 44,
                          color: context.colors.ink,
                        ),
                      ),
                    ),
                  )
                else
                  MawzoonText(
                    t(
                      'الرقم المسجّل في حسابك',
                      'The number on your account',
                    ),
                    style: context.type.sectionTitle,
                  ),
                Divider(color: context.colors.hairline, height: 28),
                MawzoonText(
                  ar ? plan.nameAr : plan.nameEn,
                  style: context.type.dishName,
                ),
                MawzoonText(
                  t(
                    'ادفع ${ltr(shekels(plan.price, language))} عند الصندوق',
                    'Pay ${shekels(plan.price, language)} at the counter',
                  ),
                  style: context.type.body,
                  color: context.colors.inkSoft,
                ),
              ],
            ),
          ),
          SizedBox(height: context.space.comfortable),
          PerkRow(
            t(
              'يُدخل الكاشير رقمك ويفعّل الخطة',
              'The cashier enters your number and turns the plan on',
            ),
          ),
          PerkRow(
            t(
              'تظهر خطتك هنا فور التفعيل',
              'Your plan shows up here the moment it is on',
            ),
          ),
          const Spacer(),
          QuietButton(
            label: t('رجوع إلى الخطط', 'Back to plans'),
            onPressed: onBack,
          ),
        ],
      ),
    );
  }
}

/// The peak moment: the plan is on. One celebration, spent here.
class _Welcome extends StatelessWidget {
  const _Welcome({
    required this.plan,
    required this.snapshot,
    required this.onDone,
    super.key,
  });

  final OfferPlan plan;
  final OffersSnapshot snapshot;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final int plates = snapshot.credits;
    final String line = plates > 0
        ? t(
            '${platesCounted(plates, language)} جاهز لك',
            '${platesCounted(plates, language)} ready for you',
          )
        : t(
            'خصم ${ltr('${plan.memberBasisPoints ~/ 100}%')} على كل طبق من الآن',
            '${plan.memberBasisPoints ~/ 100}% off every plate from now on',
          );
    return Padding(
      padding: EdgeInsetsDirectional.all(context.space.comfortable),
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 300,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                GlowOrb(color: context.colors.carb, size: 340),
                Breathing(
                  child: FoodCutout(
                    _planPhotos[1],
                    height: 270,
                  ),
                ),
              ],
            ),
          ),
          MawzoonText(
            t('أهلًا بك في موزون', 'Welcome to Mawzoon'),
            style: context.type.display.copyWith(fontSize: 30),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: context.space.snug),
          MawzoonText(
            line,
            style: context.type.body.copyWith(fontSize: 17),
            color: context.colors.inkSoft,
            textAlign: TextAlign.center,
          ),
          SizedBox(height: context.space.comfortable),
          // 6 per row, like the design: 12 plates read as two tidy rows.
          if (plates > 0)
            SizedBox(
              width: 270,
              child: PlateTokens(count: plates.clamp(0, 24)),
            ),
          const Spacer(),
          ShineCta(
            label: t('اطلب طبقك الأول', 'Order your first plate'),
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/offers_controller.dart';
import '../domain/offer_copy.dart';
import '../domain/offers.dart';
import 'offer_widgets.dart';
import 'offers_scope.dart';
import 'plans_screen.dart';

/// Meters past this many plates would be a smear; the number alone is shown.
const int maxMeterSegments = 30;

/// What a guest holds: plates left, what they saved, when it ends, and the
/// one pause. Plans don't renew by themselves, so there is no renewal date,
/// no change-plan or cancel button here: buying again is a new sale.
class MyPlanScreen extends StatefulWidget {
  /// Creates the screen.
  const MyPlanScreen({super.key});

  @override
  State<MyPlanScreen> createState() => _MyPlanScreenState();
}

class _MyPlanScreenState extends State<MyPlanScreen> {
  bool _busy = false;
  LocalizedText? _notice;

  bool get _ar => context.appLanguage == AppLanguage.arabic;
  String _t(String ar, String en) => _ar ? ar : en;

  Future<void> _pause(OffersController offers) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: context.colors.structure,
        title: MawzoonText(
          _t('إيقاف الخطة مؤقتًا؟', 'Pause your plan?'),
          style: context.type.sectionTitle,
        ),
        content: MawzoonText(
          _t(
            'تتوقف خطتك 30 يومًا ويمتد تاريخ انتهائها بنفس المدة. '
                'تُتاح مرة واحدة لكل فترة.',
            'Your plan stops for 30 days and its end date moves by the same '
                'amount. Once per period.',
          ),
          style: context.type.body,
          color: context.colors.inkSoft,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_t('رجوع', 'Back')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_t('أوقف الآن', 'Pause now')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await _run(offers.pause);
  }

  Future<void> _run(Future<bool> Function() action) async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    final bool ok = await action();
    if (!mounted) return;
    MawzoonHaptics.medium();
    setState(() {
      _busy = false;
      if (!ok) {
        _notice = const LocalizedText(
          ar: 'لم يتم ذلك. جرّب مرة أخرى بعد قليل',
          en: "That didn't go through. Try again in a moment",
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final OffersScope? scope = OffersScope.maybeOf(context);
    final OffersController? offers = scope?.controller;
    final OffersSnapshot? snap = offers?.snapshot;
    final AppLanguage language = context.appLanguage;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: MawzoonText(
          _t('خطتي', 'My plan'),
          style: context.type.sectionTitle,
        ),
      ),
      body: SafeArea(
        child: snap == null || offers == null
            ? Center(
                child: MawzoonText(
                  _t('خطتك غير متاحة الآن', 'Your plan is not available now'),
                  style: context.type.sectionTitle,
                  color: context.colors.inkSoft,
                ),
              )
            : _Body(
                snapshot: snap,
                paused: offers.paused,
                language: language,
                busy: _busy,
                notice: _notice,
                onPause: () => _pause(offers),
                onResume: () => _run(offers.resume),
                onBuy: (OffersScope.maybeOf(context)?.planSales ?? false)
                    ? () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (BuildContext context) =>
                                const PlansScreen(),
                          ),
                        )
                    : null,
              ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.snapshot,
    required this.paused,
    required this.language,
    required this.busy,
    required this.notice,
    required this.onPause,
    required this.onResume,
    required this.onBuy,
  });

  final OffersSnapshot snapshot;
  final bool paused;
  final AppLanguage language;
  final bool busy;
  final LocalizedText? notice;
  final VoidCallback onPause;
  final VoidCallback onResume;
  /// Null while plan sales are closed: no way into the plans.
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfferMembership? m = snapshot.membership;
    final OfferPlan? plan = m == null
        ? null
        : snapshot.plans.cast<OfferPlan?>().firstWhere(
              (OfferPlan? p) => p!.code == m.planCode,
              orElse: () => null,
            );
    final int left = snapshot.credits;
    final int total =
        plan == null ? left : (plan.plates > left ? plan.plates : left);
    final bool hasAnything = m != null || left > 0;
    if (!hasAnything) {
      return Padding(
        padding: EdgeInsetsDirectional.all(context.space.comfortable),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MawzoonText(
              t('لا خطة لديك بعد', "You don't have a plan yet"),
              style: context.type.display.copyWith(fontSize: 26),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: context.space.comfortable),
            if (onBuy != null)
              ShineCta(label: t('شاهد الخطط', 'See the plans'), onPressed: onBuy),
          ],
        ),
      );
    }
    final bool cardOnly = plan != null && plan.plates == 0;
    return ListView(
      padding: EdgeInsetsDirectional.all(context.space.comfortable),
      children: <Widget>[
        Container(
          clipBehavior: Clip.antiAlias,
          constraints: const BoxConstraints(minHeight: 190),
          padding: EdgeInsetsDirectional.all(context.space.comfortable),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: context.colors.hairline),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: <Color>[
                context.colors.ember.withValues(alpha: 0.14),
                context.colors.structure,
              ],
            ),
          ),
          child: Stack(
            children: <Widget>[
              const PositionedDirectional(
                end: -34,
                bottom: -40,
                child: Breathing(
                  child: FoodCutout(
                    'assets/food/components/protein_marinated_thighs.webp',
                    width: 190,
                    height: 190,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  MawzoonText(
                    plan == null
                        ? t('أطباقي', 'My plates')
                        : (ar ? plan.nameAr : plan.nameEn),
                    style: context.type.capsuleLabel,
                    color: context.colors.inkSoft,
                  ),
                  SizedBox(height: context.space.snug),
                  MawzoonText(
                    t('وفّرت حتى الآن', "You've saved so far"),
                    style: context.type.body,
                    color: context.colors.ink,
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      shekels(snapshot.saved, language),
                      key: const ValueKey<String>('saved-figure'),
                      style: context.type.display.copyWith(
                        fontSize: 44,
                        color: context.colors.carb,
                        height: 1.2,
                      ),
                    ),
                  ),
                  SizedBox(height: context.space.base),
                  if (cardOnly)
                    MawzoonText(
                      t(
                        'خصم ${ltr('${plan.memberBasisPoints ~/ 100}%')} على كل طبق',
                        '${plan.memberBasisPoints ~/ 100}% off every plate',
                      ),
                      style: context.type.body,
                    )
                  else
                    MawzoonText(
                      paused
                          ? t(
                              'أطباقك محفوظة حتى ينتهي الإيقاف',
                              'Your plates are kept until the pause ends',
                            )
                          : t(
                              'بقي ${platesCounted(left, language)}'
                                  '${total > left ? ' من $total' : ''}',
                              '${platesCounted(left, language)} left'
                                  '${total > left ? ' of $total' : ''}',
                            ),
                      key: const ValueKey<String>('plates-left'),
                      style: context.type.body,
                    ),
                ],
              ),
            ],
          ),
        ),
        if (!cardOnly &&
            !paused &&
            total > 0 &&
            total <= maxMeterSegments) ...<Widget>[
          SizedBox(height: context.space.base),
          SegmentMeter(total: total, filled: left),
        ],
        SizedBox(height: context.space.base),
        if (paused && m?.pausedUntil != null)
          MawzoonText(
            t(
              'الخطة متوقفة مؤقتًا حتى ${dayMonth(m!.pausedUntil!, language)}',
              'Paused until ${dayMonth(m.pausedUntil!, language)}',
            ),
            style: context.type.body,
            color: context.colors.carb,
          ),
        if (m != null)
          MawzoonText(
            endsOn(m.periodEnd, language),
            key: const ValueKey<String>('plan-ends'),
            style: context.type.body,
            color: context.colors.inkSoft,
          ),
        if (notice != null)
          Padding(
            padding: EdgeInsetsDirectional.only(top: context.space.snug),
            child: MawzoonText(
              notice!.resolve(language),
              style: context.type.caption,
              color: context.colors.ember,
            ),
          ),
        SizedBox(height: context.space.comfortable),
        if (m != null && paused)
          QuietButton(
            label: t('استأنف الخطة الآن', 'Resume my plan now'),
            onPressed: busy ? null : onResume,
          )
        else if (m != null && !m.pauseUsed)
          QuietButton(
            label: t('إيقاف مؤقت حتى 30 يومًا', 'Pause for up to 30 days'),
            onPressed: busy ? null : onPause,
          ),
        if (m != null) SizedBox(height: context.space.snug),
        QuietButton(
          label: t('اشترِ خطة جديدة', 'Buy a new plan'),
          onPressed: onBuy,
        ),
        SizedBox(height: context.space.base),
        MawzoonText(
          t(
            'أطباقك تبقى لك حتى تاريخ الانتهاء. لا يتجدد تلقائيًا.',
            'Your plates stay yours until the end date. Does not renew '
                'automatically.',
          ),
          style: context.type.caption,
          color: context.colors.inkSoft,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

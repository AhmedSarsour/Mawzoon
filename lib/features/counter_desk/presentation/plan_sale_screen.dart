import 'package:flutter/material.dart';
import '../../offers/presentation/plan_terms_screen.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/controls/mawzoon_input_decoration.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../cart_checkout/domain/guest_phone.dart';
import '../../offers/domain/offer_copy.dart';
import '../../offers/domain/offers.dart';
import '../application/plan_sale_controller.dart';
import '../domain/plan_desk.dart';

/// The cashier's sell-a-plan screen: the guest's number, a plan, the money.
///
/// The guest proves that number in their own app first (that is what stops a
/// plan landing on a stranger); this screen only records the sale.
class PlanSaleScreen extends StatefulWidget {
  /// Creates the screen.
  const PlanSaleScreen({required this.controller, super.key});

  /// Owns the form.
  final PlanSaleController controller;

  @override
  State<PlanSaleScreen> createState() => _PlanSaleScreenState();
}

class _PlanSaleScreenState extends State<PlanSaleScreen> {
  final TextEditingController _phone = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.start();
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.controller,
        builder: (BuildContext context, _) {
          final PlanSaleController c = widget.controller;
          final AppLanguage language = context.appLanguage;
          final bool ar = language == AppLanguage.arabic;
          String t(String a, String e) => ar ? a : e;
          // Cleared after a sale: keep the field in step with the controller.
          if (c.phoneText.isEmpty && _phone.text.isNotEmpty) _phone.clear();
          return Scaffold(
            backgroundColor: context.colors.canvas,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              scrolledUnderElevation: 0,
              title: MawzoonText(
                t('بيع خطة', 'Sell a plan'),
                style: context.type.display,
              ),
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    padding: EdgeInsetsDirectional.all(context.space.section),
                    children: <Widget>[
                      MawzoonText(
                        t(
                          'رقم جوال الزبون (أكّده في تطبيقه أولًا)',
                          "The guest's mobile (they confirm it in their app "
                              'first)',
                        ),
                        style: context.type.body,
                        color: context.colors.inkSoft,
                      ),
                      SizedBox(height: context.space.snug),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextField(
                          key: const ValueKey<String>('sale-phone'),
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          onChanged: c.setPhone,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp('[0-9٠-٩۰-۹+ -]'),
                            ),
                            LengthLimitingTextInputFormatter(16),
                          ],
                          style: context.type.macroFigure.copyWith(
                            fontSize: 28,
                            color: context.colors.ink,
                          ),
                          decoration: mawzoonInputDecoration(
                            context,
                            hint: '05X-XXX-XXXX',
                          ),
                        ),
                      ),
                      if (c.phoneText.isNotEmpty && c.phone == null)
                        MawzoonText(
                          t(
                            'هذا ليس رقم جوال إسرائيلي',
                            'Not an Israeli mobile',
                          ),
                          style: context.type.caption,
                          color: context.colors.ember,
                        ),
                      SizedBox(height: context.space.comfortable),
                      MawzoonText(
                        t('الخطة', 'Plan'),
                        style: context.type.sectionTitle,
                      ),
                      SizedBox(height: context.space.snug),
                      if (c.plans == null && !c.plansFailed)
                        const Center(child: CircularProgressIndicator())
                      else if (c.plansFailed || c.plans!.isEmpty)
                        MawzoonText(
                          t(
                            'تعذّر تحميل الخطط. تحقق من الاتصال',
                            "Couldn't load the plans. Check the connection",
                          ),
                          style: context.type.body,
                          color: context.colors.ember,
                        )
                      else
                        Wrap(
                          spacing: context.space.base,
                          runSpacing: context.space.base,
                          children: <Widget>[
                            for (final OfferPlan p in c.plans!)
                              _PlanCard(
                                plan: p,
                                selected: c.selected?.code == p.code,
                                onTap: () => c.selectPlan(p.code),
                              ),
                          ],
                        ),
                      // The guest reads these before paying; the cashier can
                      // open them on the counter screen.
                      const PlanTermsLink(),
                      SizedBox(height: context.space.base),
                      _Action(controller: c),
                      SizedBox(height: context.space.base),
                      _Result(controller: c),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.selected,
    required this.onTap,
  });

  final OfferPlan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return TactileFeedbackWell(
      onPressed: onTap,
      selected: selected,
      semanticLabel: ar ? plan.nameAr : plan.nameEn,
      child: Container(
        width: 200,
        constraints: const BoxConstraints(minHeight: 120),
        padding: EdgeInsetsDirectional.all(context.space.base),
        decoration: BoxDecoration(
          color: selected
              ? context.colors.structureElevated
              : context.colors.structure,
          borderRadius: context.space.surfaceRadius,
          border: Border.all(
            color: selected ? context.colors.olive : context.colors.hairline,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MawzoonText(
              ar ? plan.nameAr : plan.nameEn,
              style: context.type.dishName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: context.space.snug),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                shekels(plan.price, language),
                style: context.type.macroFigure.copyWith(fontSize: 30),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.controller});

  final PlanSaleController controller;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfferPlan? plan = controller.selected;
    final String? number = controller.phone;
    final bool asking = controller.phase != PlanSalePhase.editing;
    if (asking && plan != null && number != null) {
      final bool busy = controller.phase == PlanSalePhase.selling;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MawzoonText(
            t(
              'استلمت ${ltr(shekels(plan.price, language))} من '
                  '${ltr(formatIsraeliMobile(number))}؟',
              'Did you take ${shekels(plan.price, language)} from '
                  '${formatIsraeliMobile(number)}?',
            ),
            style: context.type.sectionTitle,
          ),
          SizedBox(height: context.space.snug),
          Row(
            children: <Widget>[
              Expanded(
                child: _Big(
                  label: t('نعم', 'Yes'),
                  color: context.colors.olive,
                  textColor: context.colors.onOlive,
                  onPressed: busy ? null : controller.confirm,
                ),
              ),
              SizedBox(width: context.space.snug),
              Expanded(
                child: _Big(
                  label: t('رجوع', 'Back'),
                  color: context.colors.structureElevated,
                  textColor: context.colors.ink,
                  onPressed: busy ? null : controller.back,
                ),
              ),
            ],
          ),
        ],
      );
    }
    return _Big(
      label: t('تم الدفع', 'Paid'),
      color: context.colors.ember,
      textColor: context.colors.onEmber,
      onPressed: controller.canAsk ? controller.ask : null,
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.controller});

  final PlanSaleController controller;

  @override
  Widget build(BuildContext context) {
    final PlanSaleResult? result = controller.result;
    if (result == null) return const SizedBox.shrink();
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfferPlan? sold = controller.lastSold;
    final String? soldTo = controller.lastSoldPhone;
    final (String text, bool good) = switch (result) {
      PlanSaleResult.sold => (
          t(
            'تم البيع: ${ar ? sold?.nameAr : sold?.nameEn} للرقم '
                '${ltr(formatIsraeliMobile(soldTo ?? ''))}. اطلب منه فتح التطبيق',
            'Sold: ${sold?.nameEn} to ${formatIsraeliMobile(soldTo ?? '')}. '
                'Ask them to open the app',
          ),
          true,
        ),
      PlanSaleResult.needsVerifiedPhone => (
          t(
            'هذا الرقم لم يُؤكَّد في التطبيق بعد. اطلب من الزبون أن يضغط «انضم» '
                'ويؤكد رقمه، ثم أعد المحاولة',
            "That number isn't confirmed in the app yet. Ask the guest to "
                'tap Join and confirm it, then try again',
          ),
          false,
        ),
      PlanSaleResult.unknownPlan => (
          t(
            'هذه الخطة لم تعد للبيع. اختر خطة أخرى',
            'That plan is no longer on sale. Pick another',
          ),
          false,
        ),
      PlanSaleResult.failed => (
          t(
            'لا اتصال — اضغط «نعم» مرة أخرى. لن يُسجَّل البيع مرتين',
            "No connection — tap Yes again. It can't be recorded twice",
          ),
          false,
        ),
    };
    return Container(
      key: const ValueKey<String>('sale-result'),
      padding: EdgeInsetsDirectional.all(context.space.base),
      decoration: BoxDecoration(
        color: good ? context.colors.olive : context.colors.ember,
        borderRadius: BorderRadius.circular(context.space.radiusControl),
      ),
      child: MawzoonText(
        text,
        style: context.type.buttonLabel,
        color: good ? context.colors.onOlive : context.colors.onEmber,
      ),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({
    required this.label,
    required this.color,
    required this.textColor,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onPressed,
        enabled: onPressed != null,
        semanticLabel: label,
        child: Container(
          height: 60,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onPressed == null ? context.colors.track : color,
            borderRadius: BorderRadius.circular(12),
          ),
          child: MawzoonText(
            label,
            style: context.type.buttonLabel.copyWith(fontSize: 18),
            color: onPressed == null ? context.colors.inkFaint : textColor,
          ),
        ),
      );
}

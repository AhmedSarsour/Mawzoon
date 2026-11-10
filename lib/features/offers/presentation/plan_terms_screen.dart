import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/plan_terms.dart';

/// The plan terms, section by section. Renders [PlanTerms] as written; the
/// copy and its review state live in `plan_terms.dart`.
class PlanTermsScreen extends StatelessWidget {
  /// Creates the screen.
  const PlanTermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    const DateTime? reviewed = PlanTerms.reviewedOn;
    final List<String> footer = <String>[
      if (PlanTerms.contactPhone.isNotEmpty)
        ar
            ? 'للتواصل: ${PlanTerms.contactPhone}'
            : 'Questions: ${PlanTerms.contactPhone}',
      if (reviewed != null)
        ar
            ? 'آخر مراجعة: ${_isoDay(reviewed)}'
            : 'Last reviewed: ${_isoDay(reviewed)}',
    ];
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: MawzoonText(
          ar ? 'شروط الخطط' : 'Plan terms',
          style: context.type.sectionTitle,
        ),
      ),
      body: SafeArea(
        child: ListView(
          key: const ValueKey<String>('terms.list'),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.comfortable,
            vertical: context.space.base,
          ),
          children: <Widget>[
            // Not reviewed = a draft. The screen says so rather than passing
            // unreviewed text off as final.
            if (reviewed == null)
              Padding(
                padding: EdgeInsetsDirectional.only(bottom: context.space.base),
                child: MawzoonText(
                  ar ? 'مسودة — لم تُراجع بعد' : 'Draft — not reviewed yet',
                  key: const ValueKey<String>('terms.draft'),
                  style: context.type.capsuleLabel,
                  color: context.colors.ember,
                ),
              ),
            for (final TermsSection section in PlanTerms.sections)
              Padding(
                padding: EdgeInsetsDirectional.only(bottom: context.space.base),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    MawzoonText(
                      section.heading.resolve(language),
                      style: context.type.body.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    MawzoonText(
                      section.body.resolve(language),
                      style: context.type.body,
                      color: context.colors.inkSoft,
                    ),
                  ],
                ),
              ),
            if (footer.isNotEmpty)
              MawzoonText(
                footer.join(' · '),
                style: context.type.caption,
                color: context.colors.inkSoft,
              ),
          ],
        ),
      ),
    );
  }

  /// `2026-11-02`, digits 0-9.
  static String _isoDay(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)}';
  }
}

/// Opens [PlanTermsScreen].
Future<void> openPlanTerms(BuildContext context) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const PlanTermsScreen(),
      ),
    );

/// A quiet "plan terms" link: under the join button and on the cashier's sale.
class PlanTermsLink extends StatelessWidget {
  /// Creates the link.
  const PlanTermsLink({super.key});

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String label = ar ? 'شروط الخطط' : 'Plan terms';
    return Align(
      alignment: AlignmentDirectional.center,
      child: TactileFeedbackWell(
        onPressed: () => openPlanTerms(context),
        semanticLabel: label,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          child: Center(
            widthFactor: 1,
            child: MawzoonText(
              label,
              key: const ValueKey<String>('terms.link'),
              style: context.type.capsuleLabel,
              color: context.colors.ember,
            ),
          ),
        ),
      ),
    );
  }
}

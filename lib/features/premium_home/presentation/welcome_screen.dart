import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../account/presentation/account_scope.dart';
import '../../curated_menu/data/signature_plate_catalog.dart';
import 'real_plate.dart';

/// First launch: the plate, one line, one question — then food.
///
/// The only thing asked is something the guest must answer anyway (how much
/// food), so it costs nothing and sets the default for every order after.
/// No account, no permission prompts, no slides.
class WelcomeScreen extends StatelessWidget {
  /// Creates the screen.
  const WelcomeScreen({required this.onChoose, super.key});

  /// Called with the guest's usual portion.
  final ValueChanged<PortionScale> onChoose;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final house = SignaturePlateCatalog.all.first;
    final int standard =
        house.summaryAt(PortionScale.standardBalance).displayKilocalories;
    final int athletic =
        house.summaryAt(PortionScale.athleticLoad).displayKilocalories;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.45),
                  radius: 0.9,
                  colors: <Color>[
                    context.colors.ember.withValues(alpha: 0.22),
                    context.colors.canvas.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.screenGutter,
                vertical: context.space.base,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: MawzoonText(
                      ar ? 'موزون' : 'Mawzoon',
                      style: context.type.wordmark,
                      color: context.colors.inkSoft,
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints c) =>
                          Center(
                        child: RealPlate(
                          selection: house.selectionAt(
                            PortionScale.standardBalance,
                          ),
                          width: (c.maxHeight / RealPlate.aspect)
                              .clamp(0, c.maxWidth)
                              .toDouble(),
                        ),
                      ),
                    ),
                  ),
                  MawzoonText(
                    ar
                        ? 'صحن متوازن.\nجاهز بنقرة.'
                        : 'A balanced plate.\nOne tap away.',
                    style: context.type.display,
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: context.space.tight),
                  MawzoonText(
                    ar
                        ? 'سؤال واحد، ونجهّز لك القائمة على مقاسك.'
                        : 'One question, and the menu fits you.',
                    style: context.type.body,
                    color: context.colors.inkSoft,
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: context.space.section),
                  MawzoonText(
                    ar ? 'كم جوعك عادةً؟' : 'How hungry are you usually?',
                    style: context.type.sectionTitle,
                  ),
                  SizedBox(height: context.space.snug),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _Choice(
                          title: ar ? 'وجبة عادية' : 'Regular meal',
                          detail:
                              ar ? 'حوالي $standard سعرة' : '~$standard kcal',
                          note: ar ? 'الأكثر اختيارًا' : 'Most chosen',
                          filled: true,
                          onTap: () => onChoose(PortionScale.standardBalance),
                        ),
                      ),
                      SizedBox(width: context.space.snug),
                      Expanded(
                        child: _Choice(
                          title: ar ? 'بعد التمرين' : 'After training',
                          detail: ar
                              ? 'حوالي $athletic سعرة · بروتين أكثر'
                              : '~$athletic kcal · more protein',
                          filled: false,
                          onTap: () => onChoose(PortionScale.athleticLoad),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: context.space.snug),
                  MawzoonText(
                    ar
                        ? 'تقدر تغيّره من أي طبق. بلا حساب، بلا تسجيل.'
                        : 'Change it on any plate. No account, no sign-up.',
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                    textAlign: TextAlign.center,
                  ),
                  // Disclosure (Module 16 U3). Only where the switch exists, so
                  // the shared kiosk never promises a setting it doesn't have.
                  if (AccountScope.maybeOf(context)?.analytics != null) ...<Widget>[
                    SizedBox(height: context.space.tight),
                    MawzoonText(
                      ar
                          ? 'نعدّ استخدام التطبيق دون اسمك أو رقمك لنحسّنه. يمكنك إيقافه من حسابي.'
                          : 'We count how the app is used, without your name or '
                              'number, to improve it. Turn it off in My account.',
                      key: const ValueKey<String>('welcome.analytics'),
                      style: context.type.caption,
                      color: context.colors.inkFaint,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.detail,
    required this.filled,
    required this.onTap,
    this.note,
  });

  final String title;
  final String detail;
  final String? note;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = filled ? context.colors.canvas : context.colors.ink;
    return TactileFeedbackWell(
      onPressed: onTap,
      semanticLabel: '$title، $detail',
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        padding: EdgeInsetsDirectional.all(context.space.base),
        decoration: BoxDecoration(
          color: filled ? context.colors.ink : context.colors.structure,
          borderRadius: BorderRadius.circular(context.space.radiusPlatter),
          border: filled ? null : Border.all(color: context.colors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MawzoonText(
              title,
              style: context.type.buttonLabel.copyWith(fontSize: 18),
              color: fg,
            ),
            MawzoonText(
              detail,
              style: context.type.caption,
              color: fg.withValues(alpha: 0.75),
            ),
            if (note != null) ...<Widget>[
              SizedBox(height: context.space.tight),
              MawzoonText(
                note!,
                style: context.type.caption,
                color: fg.withValues(alpha: 0.75),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

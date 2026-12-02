import 'package:flutter/material.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr, platesCounted, shekels;
import '../domain/office.dart';
import '../domain/office_copy.dart';
import 'manager_layout.dart';
import 'office_widgets.dart';

/// From opening the app to sending an order: bars against the first step, and
/// one sentence naming the biggest loss. Don't build it with nobody opening.
class FunnelCard extends StatelessWidget {
  /// Creates the card.
  const FunnelCard({required this.funnel, super.key});

  /// The counts.
  final OfficeFunnel funnel;

  /// Bars darken as they near the order.
  static const List<double> _shades = <double>[0.35, 0.55, 0.8, 1];

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final int top = funnel.appOpen == 0 ? 1 : funnel.appOpen;
    final String? drop = funnelDropText(funnel, language);
    final DateTime? oldest = funnel.oldestEventAt?.toLocal();
    final String since = oldest == null ? '' : ltr(sqlDate(oldest));
    final List<(FunnelStep, int)> steps = funnel.steps;
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OfficeCardTitle(
            ar
                ? 'من فتح التطبيق إلى الطلب'
                : 'From opening the app to ordering',
          ),
          for (int i = 0; i < steps.length; i++)
            Padding(
              padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 96,
                    child: MawzoonText(
                      funnelStepName(steps[i].$1, language),
                      style: context.type.caption,
                    ),
                  ),
                  Expanded(
                    child: _Bar(
                      share: steps[i].$2 / top,
                      color: context.colors.ember.withValues(alpha: _shades[i]),
                      height: 22,
                    ),
                  ),
                  SizedBox(width: context.space.snug),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${steps[i].$2}',
                      textDirection: TextDirection.ltr,
                      style: context.type.macroUnit.copyWith(
                        fontSize: 13,
                        color: context.colors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (drop != null)
            MawzoonText(
              drop,
              key: const ValueKey<String>('today.drop'),
              style: context.type.caption,
              color: context.colors.ember,
            ),
          if (oldest != null)
            MawzoonText(
              ar
                  ? 'يُحسب بأحداث التطبيق منذ $since (تُحفظ 90 يومًا)'
                  : 'Counted from app events since $since (kept 90 days)',
              style: context.type.caption,
              color: context.colors.inkFaint,
            ),
        ],
      ),
    );
  }
}

/// A share of a track, filled from the start side.
class _Bar extends StatelessWidget {
  const _Bar({required this.share, required this.color, required this.height});

  final double share;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        alignment: AlignmentDirectional.centerStart,
        decoration: BoxDecoration(
          color: context.colors.track,
          borderRadius: BorderRadius.circular(height / 3),
        ),
        child: FractionallySizedBox(
          widthFactor: share.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(height / 3),
            ),
          ),
        ),
      );
}

/// The best sellers, each against the first.
class TopPlatesCard extends StatelessWidget {
  /// Creates the card.
  const TopPlatesCard({required this.plates, super.key});

  /// Most first.
  final List<TopPlate> plates;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final int first =
        plates.isEmpty || plates.first.plates < 1 ? 1 : plates.first.plates;
    final List<TopPlate> shown =
        plates.take(ManagerLayout.topPlatesShown).toList();
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OfficeCardTitle(
            language == AppLanguage.arabic ? 'الأكثر طلبًا' : 'Top plates',
          ),
          for (int i = 0; i < shown.length; i++)
            Padding(
              padding: EdgeInsetsDirectional.only(bottom: context.space.base),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 22,
                    child: MawzoonText(
                      '${i + 1}',
                      style: context.type.capsuleLabel,
                      color: context.colors.inkFaint,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: MawzoonText(
                                shown[i].title,
                                style: context.type.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(width: context.space.snug),
                            MawzoonText(
                              platesCounted(shown[i].plates, language),
                              style: context.type.caption,
                              color: context.colors.inkSoft,
                            ),
                          ],
                        ),
                        _Bar(
                          share: shown[i].plates / first,
                          color: context.colors.olive,
                          height: 5,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Money given away, by source, then what was cancelled and what the welcome
/// gift bought.
class MoneyLeaksCard extends StatelessWidget {
  /// Creates the card. Show it only when [hasLeaks].
  const MoneyLeaksCard({required this.summary, super.key});

  /// The span's numbers.
  final OfficeSummary summary;

  /// Whether there is anything to say.
  static bool hasLeaks(OfficeSummary s) =>
      !s.discountTotal.isZero ||
      s.cancelledOrders > 0 ||
      s.expiredOrders > 0 ||
      s.welcomeRedeemed > 0;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    String fig(Money m) =>
        ar ? ltr(shekels(m, language)) : shekels(m, language);
    final OfficeSummary s = summary;
    final List<MapEntry<String, Money>> by = s.discounts.entries
        .where((MapEntry<String, Money> e) => e.value.minorUnits > 0)
        .toList()
      ..sort(
        (MapEntry<String, Money> a, MapEntry<String, Money> b) =>
            b.value.minorUnits.compareTo(a.value.minorUnits),
      );
    final List<Color> tones = <Color>[
      context.colors.ember,
      context.colors.carb,
      context.colors.olive,
      context.colors.inkFaint,
      context.colors.protein,
      context.colors.inkSoft,
    ];
    Color tone(int i) => tones[i % tones.length];
    final int? again = s.welcomeAgainPercent;
    final String cancelled = <String>[
      if (s.cancelledOrders > 0)
        t(
          'ملغاة: ${arabicOrders(s.cancelledOrders)} (${fig(s.cancelled)})',
          'Cancelled: ${s.cancelledOrders} (${fig(s.cancelled)})',
        ),
      if (s.expiredOrders > 0)
        t(
          'انتهى وقتها بلا دفع: ${arabicOrders(s.expiredOrders)}',
          'Timed out unpaid: ${s.expiredOrders}',
        ),
    ].join(' · ');
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OfficeCardTitle(
            t('أين ذهب المال', 'Where money went'),
            aside: t('خصومات وإلغاءات', 'Discounts and cancellations'),
          ),
          MawzoonText(
            t(
              'الخصومات: ${fig(s.discountTotal)}',
              'Discounts: ${fig(s.discountTotal)}',
            ),
            style: context.type.sectionTitle,
          ),
          if (by.isNotEmpty) ...<Widget>[
            SizedBox(height: context.space.snug),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (int i = 0; i < by.length; i++) ...<Widget>[
                      if (i > 0) SizedBox(width: context.space.micro),
                      Expanded(
                        flex: by[i].value.minorUnits,
                        child: ColoredBox(color: tone(i)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(height: context.space.snug),
            Wrap(
              key: const ValueKey<String>('today.discounts'),
              spacing: context.space.comfortable,
              runSpacing: context.space.tight,
              children: <Widget>[
                for (int i = 0; i < by.length; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: tone(i),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      SizedBox(width: context.space.tight),
                      Flexible(
                        child: MawzoonText(
                          '${discountSourceName(by[i].key, language)} ${fig(by[i].value)}',
                          style: context.type.caption,
                          color: context.colors.inkSoft,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (cancelled.isNotEmpty || s.welcomeRedeemed > 0) ...<Widget>[
            SizedBox(height: context.space.base),
            Divider(height: 1, color: context.colors.hairline),
            SizedBox(height: context.space.snug),
          ],
          if (cancelled.isNotEmpty)
            MawzoonText(
              cancelled,
              key: const ValueKey<String>('today.cancelled'),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          if (s.welcomeRedeemed > 0)
            MawzoonText(
              t(
                'هدية الترحيب: استُخدمت ${arabicTimes(s.welcomeRedeemed)} · ${fig(s.welcomeGiven)}'
                    '${again == null ? '' : ' · طلب مرة ثانية: ${ltr('$again%')} منهم'}',
                'Welcome gift: used ${s.welcomeRedeemed} times · ${fig(s.welcomeGiven)}'
                    '${again == null ? '' : ' · $again% of them ordered again'}',
              ),
              key: const ValueKey<String>('today.welcome'),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
        ],
      ),
    );
  }
}

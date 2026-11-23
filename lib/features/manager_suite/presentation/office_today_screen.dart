import 'package:flutter/material.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr;
import '../domain/office.dart';
import '../domain/office_copy.dart';
import 'office_widgets.dart';

/// The owner's first screen: the money, the leak, in one scroll.
///
/// Sales are money actually collected (paid, after discount). Each number
/// compares with the same span a week earlier, so a quiet Tuesday doesn't look
/// like a crash. Everything is computed on the server.
class OfficeTodayScreen extends StatefulWidget {
  /// Creates the screen. [today] is injectable for tests.
  const OfficeTodayScreen({required this.office, this.today, super.key});

  /// Where the numbers come from.
  final OfficeGateway office;

  /// The day the span ends on; defaults to the phone's date.
  final DateTime? today;

  @override
  State<OfficeTodayScreen> createState() => _OfficeTodayScreenState();
}

class _OfficeTodayScreenState extends State<OfficeTodayScreen> {
  OfficeRange _range = OfficeRange.today;
  OfficeSummary? _summary;
  OfficeFunnel? _funnel;
  bool _loading = true;
  bool _failed = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final int gen = ++_gen;
    setState(() => _loading = true);
    final (DateTime from, DateTime to) =
        _range.span(widget.today ?? DateTime.now());
    final List<Object?> answers = await Future.wait<Object?>(<Future<Object?>>[
      widget.office.summary(from, to),
      widget.office.funnel(from, to),
    ]);
    // A slower, older request must not overwrite a newer range.
    if (!mounted || gen != _gen) return;
    setState(() {
      _summary = answers[0] as OfficeSummary?;
      _funnel = answers[1] as OfficeFunnel?;
      _loading = false;
      _failed = _summary == null;
    });
  }

  void _pick(OfficeRange r) {
    if (r == _range) return;
    _range = r;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficeSummary? s = _summary;
    final Widget head = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.snug,
      ),
      child: OfficeChips(
        chips: <OfficeChip>[
          for (final OfficeRange r in OfficeRange.values)
            OfficeChip(
              label: switch (r) {
                OfficeRange.today => t('اليوم', 'Today'),
                OfficeRange.week => t('7 أيام', '7 days'),
                OfficeRange.month => t('30 يومًا', '30 days'),
              },
              active: r == _range,
              onTap: () => _pick(r),
            ),
        ],
      ),
    );
    if (s == null) {
      return Column(
        children: <Widget>[
          head,
          Expanded(
            child: OfficeStatus(
              loading: _loading,
              failed: _failed,
              onRetry: _load,
            ),
          ),
        ],
      );
    }
    final bool empty = s.current.collectedOrders == 0 &&
        s.current.unpaidOrders == 0 &&
        s.current.completedOrders == 0 &&
        s.cancelledOrders == 0;
    return Column(
      children: <Widget>[
        head,
        Expanded(
          child: Opacity(
            opacity: _loading ? 0.5 : 1,
            child: ListView(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.space.comfortable,
                0,
                context.space.comfortable,
                context.space.section,
              ),
              children: <Widget>[
                if (empty)
                  OfficeCard(
                    child: MawzoonText(
                      t(
                        'لا طلبات في هذه الفترة بعد',
                        'No orders in this period yet',
                      ),
                      style: context.type.body,
                      color: context.colors.inkSoft,
                    ),
                  )
                else ...<Widget>[
                  _Kpis(summary: s, range: _range),
                  SizedBox(height: context.space.base),
                  _WelcomeLine(summary: s),
                  SizedBox(height: context.space.base),
                  _Panes(summary: s, funnel: _funnel),
                  SizedBox(height: context.space.base),
                  _MoneyLeaks(summary: s),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Kpis extends StatelessWidget {
  const _Kpis({required this.summary, required this.range});

  final OfficeSummary summary;
  final OfficeRange range;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficePeriod c = summary.current;
    final OfficePeriod p = summary.previous;
    final String vs = range == OfficeRange.today
        ? t('عن نفس اليوم الأسبوع الماضي', 'vs the same day last week')
        : t('عن الفترة السابقة', 'vs the previous period');
    final Money? avgNow = c.averageOrder;
    final Money? avgBefore = p.averageOrder;
    final int? retNow = c.returningPercent;
    final int? retBefore = p.returningPercent;
    final List<_Kpi> cards = <_Kpi>[
      _Kpi(
        key: const ValueKey<String>('kpi.collected'),
        label: t('المحصّل بعد الخصم', 'Collected, after discounts'),
        value: c.collected.format(language),
        delta: changePercent(c.collected.minorUnits, p.collected.minorUnits),
        vs: vs,
        note: c.unpaidOrders == 0
            ? null
            : t(
                'لم يُدفع بعد: ${ltr(c.unpaid.format(language))} (${arabicOrders(c.unpaidOrders)})',
                'Not paid yet: ${c.unpaid.format(language)} (${c.unpaidOrders == 1 ? '1 order' : '${c.unpaidOrders} orders'})',
              ),
      ),
      _Kpi(
        key: const ValueKey<String>('kpi.completed'),
        label: t('طلبات مكتملة', 'Completed orders'),
        value: '${c.completedOrders}',
        delta: changePercent(c.completedOrders, p.completedOrders),
        vs: vs,
      ),
      _Kpi(
        key: const ValueKey<String>('kpi.average'),
        label: t('متوسط الطلب', 'Average order'),
        value: avgNow?.format(language) ?? '—',
        delta: avgNow == null || avgBefore == null
            ? null
            : changePercent(avgNow.minorUnits, avgBefore.minorUnits),
        vs: vs,
      ),
      _Kpi(
        key: const ValueKey<String>('kpi.returning'),
        label: t('زبائن عائدون', 'Returning customers'),
        value: retNow == null ? '—' : '$retNow%',
        delta: retNow == null || retBefore == null
            ? null
            : changePercent(retNow, retBefore),
        vs: vs,
        note: t(
          '${arabicCustomers(c.newCustomers)} جديد',
          '${c.newCustomers} new',
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final int cols = box.maxWidth >= 760 ? 4 : 2;
        final double gap = context.space.snug;
        final double w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final _Kpi k in cards) SizedBox(width: w, child: k),
          ],
        );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.label,
    required this.value,
    required this.delta,
    required this.vs,
    this.note,
    super.key,
  });

  final String label;
  final String value;
  final int? delta;
  final String vs;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final int sign = deltaSign(delta);
    final Color tone = sign > 0
        ? context.colors.olive
        : sign < 0
            ? context.colors.ember
            : context.colors.inkSoft;
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(label,
              style: context.type.caption, color: context.colors.inkSoft),
          ltrText(context, value, context.type.display.copyWith(fontSize: 24)),
          MawzoonText(
            '${deltaText(delta, language)}${delta == null ? '' : ' $vs'}',
            style: context.type.caption,
            color: tone,
          ),
          if (note != null)
            MawzoonText(note!,
                style: context.type.caption, color: context.colors.inkSoft),
        ],
      ),
    );
  }
}

class _WelcomeLine extends StatelessWidget {
  const _WelcomeLine({required this.summary});

  final OfficeSummary summary;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficeSummary s = summary;
    if (s.welcomeRedeemed == 0) return const SizedBox.shrink();
    final int? again = s.welcomeAgainPercent;
    final String given = s.welcomeGiven.format(language);
    return OfficeCard(
      child: MawzoonText(
        t(
          'هدية الترحيب: استُخدمت ${arabicTimes(s.welcomeRedeemed)} · ${ltr(given)}'
              '${again == null ? '' : ' · طلب مرة ثانية: ${ltr('$again%')} منهم'}',
          'Welcome gift: used ${s.welcomeRedeemed} times · $given'
              '${again == null ? '' : ' · $again% of them ordered again'}',
        ),
        key: const ValueKey<String>('today.welcome'),
        style: context.type.body,
      ),
    );
  }
}

class _Panes extends StatelessWidget {
  const _Panes({required this.summary, required this.funnel});

  final OfficeSummary summary;
  final OfficeFunnel? funnel;

  @override
  Widget build(BuildContext context) {
    final Widget hours = _HoursCard(byHour: summary.byHour);
    final Widget right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (funnel != null) _FunnelCard(funnel: funnel!),
        if (funnel != null) SizedBox(height: context.space.snug),
        _TopPlatesCard(plates: summary.topPlates),
      ],
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) => box.maxWidth >= 760
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(flex: 3, child: hours),
                SizedBox(width: context.space.snug),
                Expanded(flex: 2, child: right),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                hours,
                SizedBox(height: context.space.snug),
                right,
              ],
            ),
    );
  }
}

class _HoursCard extends StatelessWidget {
  const _HoursCard({required this.byHour});

  final List<int> byHour;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final int? peak = peakHour(byHour);
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            ar ? 'الطلبات حسب الساعة' : 'Orders by hour',
            style: context.type.capsuleLabel,
          ),
          SizedBox(height: context.space.snug),
          if (peak == null)
            MawzoonText(
              ar ? 'لا طلبات بعد' : 'No orders yet',
              style: context.type.caption,
              color: context.colors.inkSoft,
            )
          else
            SizedBox(
              height: 170,
              child: Semantics(
                label: ar
                    ? 'الذروة ${arabicOrders(byHour[peak])} عند الساعة $peak'
                    : 'Peak ${byHour[peak]} orders at $peak:00',
                child: CustomPaint(
                  key: const ValueKey<String>('today.hours'),
                  size: Size.infinite,
                  painter: HoursPainter(
                    byHour: byHour,
                    bar: context.colors.ember,
                    axis: context.colors.hairline,
                    label: context.colors.inkSoft,
                    peakLabel: context.colors.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Orders per hour as bars: one hue, drawn from 0, only the peak labelled.
/// Hours before the first order and after the last are left off, so a lunch
/// shop doesn't draw a night. O(24).
class HoursPainter extends CustomPainter {
  /// Creates the painter.
  HoursPainter({
    required this.byHour,
    required this.bar,
    required this.axis,
    required this.label,
    required this.peakLabel,
  });

  /// 24 counts.
  final List<int> byHour;

  /// Bar colour.
  final Color bar;

  /// Baseline colour.
  final Color axis;

  /// Hour labels.
  final Color label;

  /// The peak's value label.
  final Color peakLabel;

  /// The first and last hour drawn, at least [minSlots] apart.
  static (int, int) window(List<int> byHour, {int minSlots = 6}) {
    int first = byHour.indexWhere((int n) => n > 0);
    int last = byHour.lastIndexWhere((int n) => n > 0);
    if (first < 0) return (0, minSlots - 1);
    while (last - first + 1 < minSlots) {
      if (last < byHour.length - 1) {
        last++;
      } else if (first > 0) {
        first--;
      } else {
        break;
      }
    }
    return (first, last);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (int first, int last) = window(byHour);
    final int slots = last - first + 1;
    final int maxV = byHour.fold(0, (int a, int b) => b > a ? b : a);
    if (maxV == 0) return;
    const double top = 18;
    const double bottom = 18;
    final double base = size.height - bottom;
    final double slotW = size.width / slots;
    final double barW = slotW * 0.7;
    final Paint basePaint = Paint()..color = axis;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), basePaint);
    final int? peak = peakHour(byHour);
    for (int i = 0; i < slots; i++) {
      final int h = first + i;
      final double x = i * slotW + (slotW - barW) / 2;
      final double hgt = (base - top) * byHour[h] / maxV;
      if (hgt > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, base - hgt, barW, hgt),
            const Radius.circular(3),
          ),
          Paint()..color = bar,
        );
      }
      if (slots <= 12 || h.isEven) {
        _text(canvas, '$h', Offset(x + barW / 2, base + 3), label, 10);
      }
      if (h == peak) {
        _text(
          canvas,
          '${byHour[h]}',
          Offset(x + barW / 2, base - hgt - 14),
          peakLabel,
          11,
          bold: true,
        );
      }
    }
  }

  void _text(
    Canvas canvas,
    String s,
    Offset centerTop,
    Color color,
    double size, {
    bool bold = false,
  }) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(centerTop.dx - tp.width / 2, centerTop.dy));
  }

  @override
  bool shouldRepaint(HoursPainter old) =>
      old.byHour != byHour || old.bar != bar || old.label != label;
}

class _FunnelCard extends StatelessWidget {
  const _FunnelCard({required this.funnel});

  final OfficeFunnel funnel;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final int top = funnel.appOpen == 0 ? 1 : funnel.appOpen;
    final (FunnelStep, FunnelStep, int)? drop = funnel.biggestDrop;
    final DateTime? oldest = funnel.oldestEventAt;
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            ar
                ? 'من فتح التطبيق إلى الطلب'
                : 'From opening the app to ordering',
            style: context.type.capsuleLabel,
          ),
          SizedBox(height: context.space.snug),
          for (final (FunnelStep step, int n) in funnel.steps)
            Padding(
              padding: EdgeInsetsDirectional.only(bottom: context.space.tight),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 96,
                    child: MawzoonText(
                      funnelStepName(step, language),
                      style: context.type.caption,
                    ),
                  ),
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: LayoutBuilder(
                        builder: (BuildContext context, BoxConstraints b) =>
                            Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            height: 12,
                            width: b.maxWidth * (n / top).clamp(0.0, 1.0),
                            decoration: BoxDecoration(
                              color:
                                  context.colors.ember.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: context.space.snug),
                  ltrText(
                    context,
                    '$n',
                    context.type.caption,
                    color: context.colors.ink,
                  ),
                ],
              ),
            ),
          if (drop != null)
            MawzoonText(
              ar
                  ? 'أكبر خسارة: بين "${funnelStepName(drop.$1, language)}" و"${funnelStepName(drop.$2, language)}" (${arabicPeople(drop.$3)})'
                  : 'Biggest loss: between "${funnelStepName(drop.$1, language)}" and "${funnelStepName(drop.$2, language)}" (${drop.$3} people)',
              key: const ValueKey<String>('today.drop'),
              style: context.type.caption,
              color: context.colors.ember,
            ),
          if (oldest != null)
            MawzoonText(
              ar
                  ? 'يُحسب بأحداث التطبيق منذ ${oldest.toLocal().year}-${oldest.toLocal().month.toString().padLeft(2, '0')}-${oldest.toLocal().day.toString().padLeft(2, '0')} (تُحفظ 90 يومًا)'
                  : 'Counted from app events since ${oldest.toLocal().year}-${oldest.toLocal().month.toString().padLeft(2, '0')}-${oldest.toLocal().day.toString().padLeft(2, '0')} (kept 90 days)',
              style: context.type.caption,
              color: context.colors.inkFaint,
            ),
        ],
      ),
    );
  }
}

class _TopPlatesCard extends StatelessWidget {
  const _TopPlatesCard({required this.plates});

  final List<TopPlate> plates;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            ar ? 'الأكثر طلبًا' : 'Top plates',
            style: context.type.capsuleLabel,
          ),
          SizedBox(height: context.space.snug),
          if (plates.isEmpty)
            MawzoonText(
              ar ? 'لا طلبات بعد' : 'No orders yet',
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          for (final TopPlate p in plates.take(3))
            Padding(
              padding: EdgeInsetsDirectional.only(bottom: context.space.tight),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(p.title, style: context.type.body),
                  ),
                  ltrText(
                    context,
                    '${p.plates}',
                    context.type.body,
                    color: context.colors.inkSoft,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MoneyLeaks extends StatelessWidget {
  const _MoneyLeaks({required this.summary});

  final OfficeSummary summary;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficeSummary s = summary;
    final List<MapEntry<String, Money>> by = s.discounts.entries.toList()
      ..sort(
        (MapEntry<String, Money> a, MapEntry<String, Money> b) =>
            b.value.minorUnits.compareTo(a.value.minorUnits),
      );
    String fig(Money m) => ar ? ltr(m.format(language)) : m.format(language);
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            t(
              'الخصومات: ${fig(s.discountTotal)}',
              'Discounts: ${fig(s.discountTotal)}',
            ),
            style: context.type.capsuleLabel,
          ),
          if (by.isNotEmpty)
            MawzoonText(
              by
                  .map((MapEntry<String, Money> e) =>
                      '${discountSourceName(e.key, language)} ${fig(e.value)}')
                  .join(' · '),
              key: const ValueKey<String>('today.discounts'),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          SizedBox(height: context.space.tight),
          MawzoonText(
            t(
              'ملغاة: ${arabicOrders(s.cancelledOrders)} (${fig(s.cancelled)})'
                  '${s.expiredOrders == 0 ? '' : ' · انتهى وقتها بلا دفع: ${arabicOrders(s.expiredOrders)}'}',
              'Cancelled: ${s.cancelledOrders} (${fig(s.cancelled)})'
                  '${s.expiredOrders == 0 ? '' : ' · timed out unpaid: ${s.expiredOrders}'}',
            ),
            key: const ValueKey<String>('today.cancelled'),
            style: context.type.caption,
            color: context.colors.inkSoft,
          ),
        ],
      ),
    );
  }
}

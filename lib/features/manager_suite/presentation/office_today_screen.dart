import 'package:flutter/material.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr, shekels;
import '../application/manager_suite_controller.dart';
import '../domain/attention.dart';
import '../domain/office.dart';
import '../domain/office_copy.dart';
import '../domain/office_help.dart';
import '../domain/offers_admin.dart';
import 'manager_layout.dart';
import 'office_attention_card.dart';
import 'office_page_header.dart';
import 'office_segmented.dart';
import 'office_today_cards.dart';
import 'office_widgets.dart';

/// The owner's first screen: the money, what needs them, then the leaks.
///
/// Sales are money actually collected (paid, after discount). Each number
/// compares with the same span a week earlier, so a quiet Tuesday doesn't look
/// like a crash. Everything is computed on the server.
class OfficeTodayScreen extends StatefulWidget {
  /// Creates the screen. [today] is injectable for tests.
  const OfficeTodayScreen({
    required this.office,
    this.today,
    this.controller,
    this.offers,
    this.onNavigate,
    super.key,
  });

  /// Where the numbers come from.
  final OfficeGateway office;

  /// The day the span ends on; defaults to the phone's date.
  final DateTime? today;

  /// The stock, for "needs attention". Null: stock is left out.
  final ManagerSuiteController? controller;

  /// The coupons, for "needs attention". Null: coupons are left out.
  final OffersAdmin? offers;

  /// Takes an alert's action to its page.
  final OfficeNavigate? onNavigate;

  @override
  State<OfficeTodayScreen> createState() => _OfficeTodayScreenState();
}

class _OfficeTodayScreenState extends State<OfficeTodayScreen> {
  OfficeRange _range = OfficeRange.today;
  OfficeSummary? _summary;
  OfficeFunnel? _funnel;
  List<AdminCoupon>? _coupons;
  bool _loading = true;
  bool _failed = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadCoupons();
  }

  @override
  void didUpdateWidget(OfficeTodayScreen old) {
    super.didUpdateWidget(old);
    if ((old.offers == null) != (widget.offers == null)) _loadCoupons();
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

  /// Apart from the numbers: coupons don't depend on the range, and a slow
  /// answer shouldn't hold the money back.
  Future<void> _loadCoupons() async {
    final List<AdminCoupon>? rows = await widget.offers?.coupons();
    if (mounted) setState(() => _coupons = rows);
  }

  void _pick(OfficeRange r) {
    _range = r;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficeSummary? s = _summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OfficePageHeader(
          title: t('اليوم', 'Today'),
          help: OfficeHelpPage.today,
          trailing: <Widget>[
            OfficeSegmented<OfficeRange>(
              values: OfficeRange.values,
              selected: _range,
              label: (OfficeRange r) => switch (r) {
                OfficeRange.today => t('اليوم', 'Today'),
                OfficeRange.week => t('7 أيام', '7 days'),
                OfficeRange.month => t('30 يومًا', '30 days'),
              },
              onSelected: _pick,
            ),
          ],
        ),
        Expanded(
          child: s == null
              ? OfficeStatus(
                  loading: _loading,
                  failed: _failed,
                  onRetry: () {
                    _load();
                    _loadCoupons();
                  },
                )
              : Opacity(
                  opacity: _loading ? ManagerLayout.staleOpacity : 1,
                  child: _body(context, s),
                ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, OfficeSummary s) {
    final OfficeFunnel? funnel = _funnel;
    final Widget? funnelCard = funnel == null || funnel.appOpen == 0
        ? null
        : FunnelCard(funnel: funnel);
    final Widget? plates =
        s.topPlates.isEmpty ? null : TopPlatesCard(plates: s.topPlates);
    final SizedBox gap = SizedBox(height: context.space.base);
    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.section,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Numbers(summary: s, range: _range),
          gap,
          _attention(s),
          if (funnelCard != null || plates != null) ...<Widget>[
            gap,
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final bool side =
                    box.maxWidth >= ManagerLayout.todayColumnsBreakpoint &&
                        funnelCard != null &&
                        plates != null;
                if (side) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: funnelCard),
                      SizedBox(width: context.space.base),
                      Expanded(child: plates),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (funnelCard != null) funnelCard,
                    if (funnelCard != null && plates != null) gap,
                    if (plates != null) plates,
                  ],
                );
              },
            ),
          ],
          if (MoneyLeaksCard.hasLeaks(s)) ...<Widget>[
            gap,
            MoneyLeaksCard(summary: s),
          ],
        ],
      ),
    );
  }

  Widget _attention(OfficeSummary s) {
    final DateTime now = widget.today ?? DateTime.now();
    final ManagerSuiteController? stock = widget.controller;
    Widget card(BuildContext context, Widget? _) => OfficeAttentionCard(
          now: now,
          onNavigate: widget.onNavigate,
          items: attentionItems(
            now: now,
            cap: ManagerLayout.attentionCap,
            couponWarnDays: ManagerLayout.couponExpiryWarnDays,
            availability: stock?.availability,
            unpaidOrders: s.current.unpaidOrders,
            coupons: _coupons,
          ),
        );
    // Live: a delivery logged elsewhere clears its line at once.
    return stock == null
        ? Builder(builder: (BuildContext c) => card(c, null))
        : ListenableBuilder(listenable: stock, builder: card);
  }
}

/// The day's money in the one dark block, three smaller numbers beside it.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.summary, required this.range});

  final OfficeSummary summary;
  final OfficeRange range;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficePeriod c = summary.current;
    final OfficePeriod p = summary.previous;
    final Money? avgNow = c.averageOrder;
    final Money? avgBefore = p.averageOrder;
    final int? retNow = c.returningPercent;
    final int? retBefore = p.returningPercent;
    final List<_Kpi> kpis = <_Kpi>[
      _Kpi(
        id: 'completed',
        label: t('طلبات مكتملة', 'Completed orders'),
        value: '${c.completedOrders}',
        delta: changePercent(c.completedOrders, p.completedOrders),
      ),
      _Kpi(
        id: 'average',
        label: t('متوسط الطلب', 'Average order'),
        value: avgNow == null ? '—' : shekels(avgNow, language),
        delta: avgNow == null || avgBefore == null
            ? null
            : changePercent(avgNow.minorUnits, avgBefore.minorUnits),
      ),
      _Kpi(
        id: 'returning',
        label: t('زبائن عائدون', 'Returning customers'),
        value: retNow == null ? '—' : '$retNow%',
        delta: retNow == null || retBefore == null
            ? null
            : changePercent(retNow, retBefore),
        // "label: number" needs no Arabic noun agreement.
        note: c.newCustomers == 0
            ? null
            : t('جدد: ${c.newCustomers}', 'New: ${c.newCustomers}'),
      ),
    ];
    final Widget hero = _Hero(summary: summary, range: range);
    final SizedBox gap =
        SizedBox(width: context.space.snug, height: context.space.snug);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxWidth >= ManagerLayout.todayColumnsBreakpoint) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(flex: 31, child: hero),
                SizedBox(width: context.space.base),
                Expanded(
                  flex: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final _Kpi k in kpis) ...<Widget>[
                        if (k != kpis.first) gap,
                        Expanded(child: _KpiTile(kpi: k, inline: true)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        // Three across while each tile can hold its text at this size.
        final double scale = MediaQuery.textScalerOf(context).scale(100) / 100;
        final bool across = (box.maxWidth - context.space.snug * 2) / 3 >=
            ManagerLayout.kpiMinTileWidth * scale;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            hero,
            gap,
            if (across)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final _Kpi k in kpis) ...<Widget>[
                      if (k != kpis.first) gap,
                      Expanded(child: _KpiTile(kpi: k, inline: false)),
                    ],
                  ],
                ),
              )
            else
              for (final _Kpi k in kpis) ...<Widget>[
                if (k != kpis.first) gap,
                _KpiTile(kpi: k, inline: true),
              ],
          ],
        );
      },
    );
  }
}

/// A money figure that reads left to right inside Arabic.
String _money(Money m, AppLanguage l) =>
    l == AppLanguage.arabic ? ltr(shekels(m, l)) : shekels(m, l);

class _Hero extends StatelessWidget {
  const _Hero({required this.summary, required this.range});

  final OfficeSummary summary;
  final OfficeRange range;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final hero = officeHeroColors(context);
    final OfficePeriod c = summary.current;
    final int? delta =
        changePercent(c.collected.minorUnits, summary.previous.collected.minorUnits);
    final bool empty = c.collectedOrders == 0 &&
        c.unpaidOrders == 0 &&
        c.completedOrders == 0 &&
        summary.cancelledOrders == 0;
    final int? peak = peakHour(summary.byHour);
    final Color? border = hero.border;
    return Container(
      key: const ValueKey<String>('kpi.collected'),
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.loose,
        context.space.comfortable,
        context.space.loose,
        context.space.base,
      ),
      decoration: BoxDecoration(
        color: hero.background,
        borderRadius: BorderRadius.circular(ManagerLayout.heroRadius),
        border: border == null ? null : Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            t('المحصّل بعد الخصم', 'Collected, after discounts'),
            style: context.type.capsuleLabel,
            color: hero.inkSoft,
          ),
          SizedBox(height: context.space.tight),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            // One left-to-right line, so it needs no isolate marks, and is
            // laid out as tall as it measures.
            child: Text(
              shekels(c.collected, language),
              textDirection: TextDirection.ltr,
              maxLines: 1,
              softWrap: false,
              style: context.type.macroFigure.copyWith(
                fontSize: ManagerLayout.heroFigureSize,
                color: hero.ink,
              ),
            ),
          ),
          SizedBox(height: context.space.snug),
          Wrap(
            spacing: context.space.snug,
            runSpacing: context.space.tight,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _DeltaChip(percent: delta, onHero: true),
              if (delta != null)
                MawzoonText(
                  range == OfficeRange.today
                      ? t(
                          'عن نفس اليوم الأسبوع الماضي',
                          'vs the same day last week',
                        )
                      : t('عن الفترة السابقة', 'vs the previous period'),
                  style: context.type.caption,
                  color: hero.inkSoft,
                ),
            ],
          ),
          if (c.unpaidOrders > 0)
            MawzoonText(
              t(
                'لم يُدفع بعد: ${_money(c.unpaid, language)} (${arabicOrders(c.unpaidOrders)})',
                'Not paid yet: ${_money(c.unpaid, language)} (${c.unpaidOrders == 1 ? '1 order' : '${c.unpaidOrders} orders'})',
              ),
              style: context.type.caption,
              color: hero.inkSoft,
            ),
          SizedBox(height: context.space.snug),
          if (empty || peak == null)
            MawzoonText(
              empty
                  ? t('لا طلبات في هذه الفترة بعد', 'No orders in this period yet')
                  : t('لا طلبات بعد', 'No orders yet'),
              style: context.type.body,
              color: hero.inkSoft,
            )
          else
            SizedBox(
              height: ManagerLayout.heroChartHeight,
              width: double.infinity,
              child: Semantics(
                label: t(
                  'الذروة ${arabicOrders(summary.byHour[peak])} عند الساعة $peak',
                  'Peak ${summary.byHour[peak]} orders at $peak:00',
                ),
                child: CustomPaint(
                  key: const ValueKey<String>('today.hours'),
                  size: Size.infinite,
                  painter: HoursPainter(
                    byHour: summary.byHour,
                    bar: hero.bar,
                    peakBar: context.colors.ember,
                    axis: hero.bar,
                    label: hero.inkSoft,
                    peakLabel: hero.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// `▲ 12%` as a pill. Left to right, so the arrow leads in both languages.
class _DeltaChip extends StatelessWidget {
  const _DeltaChip({required this.percent, this.onHero = false});

  final int? percent;
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final int sign = deltaSign(percent);
    final Color tone = sign > 0
        ? context.colors.olive
        : sign < 0
            ? context.colors.protein
            : context.colors.inkSoft;
    final hero = officeHeroColors(context);
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.space.snug,
        vertical: context.space.micro,
      ),
      decoration: BoxDecoration(
        color: !onHero
            ? officeWash(tone)
            : sign == 0
                ? hero.bar
                : tone.withValues(alpha: 0.4),
        borderRadius: context.space.pillRadius,
      ),
      child: Text(
        deltaText(percent, context.appLanguage),
        textDirection: TextDirection.ltr,
        style: context.type.macroUnit.copyWith(
          fontSize: 12,
          color: onHero ? hero.ink : tone,
        ),
      ),
    );
  }
}

final class _Kpi {
  const _Kpi({
    required this.id,
    required this.label,
    required this.value,
    required this.delta,
    this.note,
  });

  final String id;
  final String label;
  final String value;
  final int? delta;
  final String? note;
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.kpi, required this.inline});

  final _Kpi kpi;

  /// Chip at the end of the row (room to spare), else under the figure.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final String? note = kpi.note;
    final Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        MawzoonText(
          kpi.label,
          style: context.type.caption,
          color: context.colors.inkSoft,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            kpi.value,
            textDirection: TextDirection.ltr,
            maxLines: 1,
            softWrap: false,
            style: context.type.macroFigure.copyWith(
              fontSize: 22,
              color: context.colors.ink,
            ),
          ),
        ),
        if (note != null)
          MawzoonText(
            note,
            style: context.type.caption,
            color: context.colors.inkFaint,
          ),
      ],
    );
    return OfficeCard(
      key: ValueKey<String>('kpi.${kpi.id}'),
      child: inline
          ? Row(
              children: <Widget>[
                Expanded(child: words),
                SizedBox(width: context.space.snug),
                _DeltaChip(percent: kpi.delta),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                words,
                SizedBox(height: context.space.tight),
                _DeltaChip(percent: kpi.delta),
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
    this.peakBar,
  });

  /// The peak's bar, when it should stand out. Null: like the others.
  final Color? peakBar;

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
          Paint()..color = h == peak ? peakBar ?? bar : bar,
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
      old.byHour != byHour ||
      old.bar != bar ||
      old.peakBar != peakBar ||
      old.label != label;
}

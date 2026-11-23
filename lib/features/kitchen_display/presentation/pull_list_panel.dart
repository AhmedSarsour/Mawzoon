import 'package:flutter/material.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/kitchen_station.dart';
import '../domain/prep_forecast.dart';
import '../domain/pull_list.dart';
import 'kitchen_ticket_card.dart' show KdsMetrics;

/// "Pull now": the grams still owed across every open ticket, by station, so a
/// cook fetches everything from the walk-in in one trip instead of one ticket
/// at a time. It shrinks as stations are ticked.
class PullListBody extends StatelessWidget {
  /// Creates the list.
  const PullListBody({required this.groups, required this.tickets, super.key});

  /// Rows by station.
  final List<PullGroup> groups;

  /// Tickets the totals cover.
  final int tickets;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MawzoonText(
          ar
              ? 'مجموع ما تبقّى في ${arabicTickets(tickets)}'
              : 'Still owed across ${tickets == 1 ? '1 ticket' : '$tickets tickets'}',
          style: context.type.caption,
          color: context.colors.inkFaint,
        ),
        SizedBox(height: context.space.snug),
        if (groups.isEmpty)
          MawzoonText(
            ar ? 'لا شيء للسحب' : 'Nothing to pull',
            key: const ValueKey<String>('kds.pull.empty'),
            style: context.type.body,
            color: context.colors.inkFaint,
          ),
        for (final PullGroup g in groups) ...<Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: switch (g.station) {
                    KitchenStation.grill => context.colors.protein,
                    KitchenStation.starch => context.colors.carb,
                    KitchenStation.prep => context.colors.fiber,
                  },
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(width: context.space.snug),
              MawzoonText(
                g.station.label.resolve(language),
                style: context.type.tagLabel,
                color: context.colors.inkFaint,
              ),
            ],
          ),
          SizedBox(height: context.space.tight),
          for (final PullRow r in g.rows)
            Container(
              key: ValueKey<String>('kds.pull.${r.option.id}'),
              margin: EdgeInsetsDirectional.only(bottom: context.space.tight),
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.snug,
                vertical: context.space.tight,
              ),
              decoration: BoxDecoration(
                color: context.colors.structureElevated,
                borderRadius: context.space.controlRadius,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(
                      '${r.option.name.resolve(language)}  ·  '
                      '${ar ? arabicPlates(r.plates) : '${r.plates} ${r.plates == 1 ? 'plate' : 'plates'}'}',
                      style: context.type.body,
                    ),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '${r.grams.round()}g',
                      style: context.type.dishName.copyWith(
                        color: context.colors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(height: context.space.snug),
        ],
      ],
    );
  }
}

/// The tablet's side panel.
class PullListPanel extends StatelessWidget {
  /// Creates the panel.
  const PullListPanel({required this.groups, required this.tickets, super.key});

  /// Rows by station.
  final List<PullGroup> groups;

  /// Tickets the totals cover.
  final int tickets;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    return Container(
      key: const ValueKey<String>('kds.pull.panel'),
      width: 280,
      decoration: BoxDecoration(
        color: context.colors.structure,
        border: Border(
          left: BorderSide(color: context.colors.hairline),
          right: BorderSide(color: context.colors.hairline),
        ),
      ),
      child: ListView(
        padding: EdgeInsetsDirectional.all(context.space.comfortable),
        children: <Widget>[
          MawzoonText(
            ar ? 'اسحب الآن' : 'Pull now',
            style: context.type.sectionTitle,
          ),
          SizedBox(height: context.space.tight),
          PullListBody(groups: groups, tickets: tickets),
        ],
      ),
    );
  }
}

/// The narrow board's collapsible strip: one line when closed.
class PullListStrip extends StatefulWidget {
  /// Creates the strip.
  const PullListStrip({required this.groups, required this.tickets, super.key});

  /// Rows by station.
  final List<PullGroup> groups;

  /// Tickets the totals cover.
  final int tickets;

  @override
  State<PullListStrip> createState() => _PullListStripState();
}

class _PullListStripState extends State<PullListStrip> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final int rows =
        widget.groups.fold(0, (int a, PullGroup g) => a + g.rows.length);
    return Container(
      key: const ValueKey<String>('kds.pull.strip'),
      margin: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.snug,
      ),
      decoration: BoxDecoration(
        color: context.colors.structure,
        borderRadius: context.space.surfaceRadius,
        border: Border.all(color: context.colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TactileFeedbackWell(
            onPressed: () => setState(() => _open = !_open),
            semanticLabel: ar ? 'اسحب الآن' : 'Pull now',
            child: Container(
              constraints:
                  const BoxConstraints(minHeight: KdsMetrics.touchTarget),
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.base,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(
                      ar ? 'اسحب الآن · $rows' : 'Pull now · $rows',
                      style: context.type.dishName,
                    ),
                  ),
                  Icon(
                    _open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: context.colors.inkSoft,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.space.base,
                0,
                context.space.base,
                context.space.base,
              ),
              child: PullListBody(
                groups: widget.groups,
                tickets: widget.tickets,
              ),
            ),
        ],
      ),
    );
  }
}

/// What the walk-in is short on, from the same numbers that hide sold-out
/// dishes from guests. Empty when nothing is low.
class LowStockStrip extends StatelessWidget {
  /// Creates the strip.
  const LowStockStrip({required this.items, super.key});

  /// Low and sold-out components.
  final List<LowStockItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.snug,
      ),
      child: Wrap(
        key: const ValueKey<String>('kds.lowstock'),
        spacing: context.space.snug,
        runSpacing: context.space.snug,
        children: <Widget>[
          for (final LowStockItem i in items)
            Container(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.snug + 2,
                vertical: context.space.tight,
              ),
              decoration: BoxDecoration(
                color:
                    (i.soldOut ? context.colors.protein : context.colors.carb)
                        .withValues(alpha: 0.16),
                borderRadius: context.space.controlRadius,
                border: Border.all(
                  color:
                      (i.soldOut ? context.colors.protein : context.colors.carb)
                          .withValues(alpha: 0.5),
                ),
              ),
              child: MawzoonText(
                i.soldOut
                    ? (ar
                        ? '${i.option.name.ar}: نفدت'
                        : '${i.option.name.en}: sold out')
                    : (ar
                        ? '${i.option.name.ar}: يكفي ~${arabicPlates(i.portions)}'
                        : '${i.option.name.en}: ~${i.portions} ${i.portions == 1 ? 'plate' : 'plates'} left'),
                style: context.type.caption,
                color: context.colors.ink,
              ),
            ),
        ],
      ),
    );
  }
}

/// "Prep for today": the average use on this weekday over the last 4 weeks,
/// against what is in the walk-in. With too little history it says so instead
/// of guessing. Collapsed to one line; asks the server once, on opening the
/// board.
class PrepCard extends StatefulWidget {
  /// Creates the card.
  const PrepCard({required this.source, super.key});

  /// Where the forecast comes from.
  final PrepSource source;

  @override
  State<PrepCard> createState() => _PrepCardState();
}

class _PrepCardState extends State<PrepCard> {
  PrepForecast? _forecast;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.source.forecast().then((PrepForecast? f) {
      if (mounted) setState(() => _forecast = f);
    });
  }

  @override
  Widget build(BuildContext context) {
    final PrepForecast? f = _forecast;
    // No answer (offline, not allowed): nothing to say, nothing in the way.
    if (f == null) return const SizedBox.shrink();
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return Container(
      key: const ValueKey<String>('kds.prep'),
      margin: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.snug,
      ),
      decoration: BoxDecoration(
        color: context.colors.structure,
        borderRadius: context.space.surfaceRadius,
        border: Border.all(color: context.colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TactileFeedbackWell(
            onPressed: () => setState(() => _open = !_open),
            semanticLabel: ar ? 'تحضير اليوم' : 'Prep for today',
            child: Container(
              constraints:
                  const BoxConstraints(minHeight: KdsMetrics.touchTarget),
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.base,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(
                      ar ? 'تحضير اليوم' : 'Prep for today',
                      style: context.type.dishName,
                    ),
                  ),
                  Icon(
                    _open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: context.colors.inkSoft,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.space.base,
                0,
                context.space.base,
                context.space.base,
              ),
              child: switch (f) {
                PrepThin() => MawzoonText(
                    ar ? 'لا يوجد سجل كافٍ بعد' : 'Not enough history yet',
                    key: const ValueKey<String>('kds.prep.thin'),
                    style: context.type.body,
                    color: context.colors.inkSoft,
                  ),
                PrepReady(:final List<PrepItem> items) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      MawzoonText(
                        ar
                            ? 'متوسط آخر 4 أسابيع في مثل هذا اليوم'
                            : 'Average of the last 4 same weekdays',
                        style: context.type.caption,
                        color: context.colors.inkFaint,
                      ),
                      SizedBox(height: context.space.snug),
                      for (final PrepItem i in items)
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            bottom: context.space.tight,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: MawzoonText(
                                  ar ? i.nameAr : i.nameEn,
                                  style: context.type.body,
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '~${i.average}${prepUnit(i.unit)}  /  ${i.stock}${prepUnit(i.unit)}',
                                  style: context.type.caption.copyWith(
                                    color: i.stock < i.average
                                        ? context.colors.ember
                                        : context.colors.inkSoft,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              },
            ),
        ],
      ),
    );
  }
}

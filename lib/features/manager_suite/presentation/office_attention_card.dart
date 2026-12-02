import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/attention.dart';
import '../domain/attention_copy.dart';
import '../domain/manager_navigation.dart';
import '../domain/office.dart' show OrderFilter;
import 'manager_layout.dart';
import 'office_widgets.dart';

/// Moves the office to a page, optionally to an Offers part or an orders
/// filter.
typedef OfficeNavigate = void Function(
  ManagerTab tab, {
  OffersSection? section,
  OrderFilter? filter,
});

/// Problems as sentences with one action each: a to-do list is read, a chart
/// has to be interpreted (recognition over recall). Never hidden: "all clear"
/// is an answer too.
class OfficeAttentionCard extends StatelessWidget {
  /// Creates the card.
  const OfficeAttentionCard({
    required this.items,
    required this.now,
    this.onNavigate,
    super.key,
  });

  /// Worst first, already capped.
  final List<AttentionItem> items;

  /// For "ends tomorrow".
  final DateTime now;

  /// Takes a row's action. Null: rows only inform.
  final OfficeNavigate? onNavigate;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return OfficeCard(
      key: const ValueKey<String>('today.attention'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OfficeCardTitle(
            ar ? 'يحتاج انتباهك' : 'Needs your attention',
            aside:
                items.isEmpty ? null : mattersCounted(items.length, language),
          ),
          if (items.isEmpty)
            Row(
              children: <Widget>[
                Icon(
                  Icons.check_circle_outline,
                  size: 20,
                  color: context.colors.olive,
                ),
                SizedBox(width: context.space.snug),
                Expanded(
                  child: MawzoonText(
                    ar ? 'كل شيء على ما يرام' : 'All clear',
                    style: context.type.body,
                    color: context.colors.inkSoft,
                  ),
                ),
              ],
            )
          else
            for (final AttentionItem item in items)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  top: item == items.first ? 0 : context.space.snug,
                ),
                child: _Row(item: item, now: now, onNavigate: onNavigate),
              ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.now, this.onNavigate});

  final AttentionItem item;
  final DateTime now;
  final OfficeNavigate? onNavigate;

  @override
  Widget build(BuildContext context) {
    final AttentionText words =
        describeAttention(item, context.appLanguage, now: now);
    final (String id, IconData icon, Color tone) = switch (item) {
      SoldOutAttention() => (
          'soldOut',
          Icons.error_outline,
          context.colors.protein,
        ),
      UnpaidAttention() => ('unpaid', Icons.schedule, context.colors.carb),
      RunningLowAttention() => (
          'low',
          Icons.inventory_2_outlined,
          context.colors.carb,
        ),
      CouponEndingAttention(:final String code) => (
          'coupon.$code',
          Icons.local_offer_outlined,
          context.colors.olive,
        ),
    };
    final OfficeNavigate? go = onNavigate;
    return TactileFeedbackWell(
      key: ValueKey<String>('attention.$id'),
      onPressed: go == null
          ? null
          : () {
              final AttentionTarget to = attentionTarget(item);
              go(to.tab, section: to.section, filter: to.filter);
            },
      semanticLabel: '${words.title}. ${words.detail}. ${words.action}',
      child: Container(
        constraints:
            const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
        padding: EdgeInsetsDirectional.all(context.space.base),
        decoration: BoxDecoration(
          color: context.colors.structureElevated,
          borderRadius: context.space.controlRadius,
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) => Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: officeWash(tone),
                  borderRadius: context.space.controlRadius,
                ),
                child: Icon(icon, size: 18, color: tone),
              ),
              SizedBox(width: context.space.base),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    MawzoonText(
                      words.title,
                      style: context.type.dishName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    MawzoonText(
                      words.detail,
                      style: context.type.caption,
                      color: context.colors.inkSoft,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (go != null) ...<Widget>[
                SizedBox(width: context.space.snug),
                // On a phone the arrow alone: the sentence needs the room.
                if (box.maxWidth >= 420) ...<Widget>[
                  MawzoonText(
                    words.action,
                    style: context.type.capsuleLabel,
                    color: context.colors.ember,
                  ),
                  SizedBox(width: context.space.tight),
                ],
                // Mirrors itself in Arabic.
                Icon(
                  Icons.arrow_forward,
                  size: 16,
                  color: context.colors.ember,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

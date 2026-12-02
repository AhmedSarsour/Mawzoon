import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'manager_layout.dart';
import 'office_widgets.dart';

/// One coupon, plan, held-back dish or sale: what its row shows and what can be
/// done with it.
final class OfferItem {
  /// Creates the item.
  const OfferItem({
    required this.id,
    required this.title,
    required this.subtitle,
    this.code,
    this.on,
    this.onToggle,
    this.onEdit,
    this.actionLabel,
    this.onAction,
    this.facts = const <(String, String)>[],
  });

  /// Stable across reloads, so the picked one stays picked.
  final String id;

  /// The row's first line.
  final String title;

  /// Its second.
  final String subtitle;

  /// A coupon code, drawn as a ticket.
  final String? code;

  /// Switched on. Null: nothing to switch.
  final bool? on;

  /// Switches it.
  final ValueChanged<bool>? onToggle;

  /// Opens its form.
  final VoidCallback? onEdit;

  /// Its one other action ("Refund"), if any.
  final String? actionLabel;

  /// Does it.
  final VoidCallback? onAction;

  /// Label and value lines for the detail pane.
  final List<(String, String)> facts;
}

/// The list of one Offers part. Wide: pick a row, act on it in the pane beside
/// (progressive disclosure: no row of buttons per line). Narrow: tap a row to
/// edit it.
class OfferList extends StatelessWidget {
  /// Creates the list.
  const OfferList({
    required this.items,
    required this.empty,
    required this.selected,
    required this.onSelect,
    this.note,
    super.key,
  });

  /// The rows.
  final List<OfferItem> items;

  /// What to say with none.
  final String empty;

  /// The picked item's id; the first one until a pick.
  final String? selected;

  /// Called with a picked id (wide).
  final ValueChanged<String> onSelect;

  /// One line of context above the list.
  final String? note;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final bool wide =
              box.maxWidth >= ManagerLayout.splitBreakpoint && items.isNotEmpty;
          final OfferItem? picked = !wide
              ? null
              : items.firstWhere(
                  (OfferItem i) => i.id == selected,
                  orElse: () => items.first,
                );
          final String? lead = note;
          final Widget list = SingleChildScrollView(
            key: const ValueKey<String>('offers.list'),
            padding: EdgeInsetsDirectional.fromSTEB(
              context.space.comfortable,
              0,
              wide ? context.space.base : context.space.comfortable,
              context.space.section,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (lead != null)
                  Padding(
                    padding:
                        EdgeInsetsDirectional.only(bottom: context.space.base),
                    child: MawzoonText(
                      lead,
                      style: context.type.caption,
                      color: context.colors.inkSoft,
                    ),
                  ),
                if (items.isEmpty)
                  OfficeCard(
                    child: MawzoonText(
                      empty,
                      style: context.type.body,
                      color: context.colors.inkSoft,
                    ),
                  ),
                for (final OfferItem i in items)
                  Padding(
                    padding:
                        EdgeInsetsDirectional.only(bottom: context.space.snug),
                    child: _Row(
                      key: ValueKey<String>('offer.${i.id}'),
                      item: i,
                      wide: wide,
                      selected: i.id == picked?.id,
                      onTap: wide ? () => onSelect(i.id) : i.onEdit,
                    ),
                  ),
              ],
            ),
          );
          if (picked == null) return list;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: list),
              Padding(
                padding: EdgeInsetsDirectional.only(
                  end: context.space.comfortable,
                  bottom: context.space.comfortable,
                ),
                child: SizedBox(
                  width: ManagerLayout.detailPaneWidth,
                  child: _Detail(item: picked),
                ),
              ),
            ],
          );
        },
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.wide,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final OfferItem item;
  final bool wide;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? code = item.code;
    final bool off = item.on == false;
    final bool? on = item.on;
    final ValueChanged<bool>? toggle = item.onToggle;
    final String? action = item.actionLabel;
    return Container(
      constraints: const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
      padding: EdgeInsetsDirectional.symmetric(horizontal: context.space.base),
      decoration: BoxDecoration(
        color: officeCardColor(context),
        borderRadius: context.space.surfaceRadius,
        border: Border.all(
          color: selected ? context.colors.ember : context.colors.hairline,
        ),
      ),
      child: Row(
        children: <Widget>[
          // The words are the tap target; the switch beside them keeps its own
          // semantics.
          Expanded(
            child: TactileFeedbackWell(
              onPressed: onTap,
              enabled: onTap != null,
              selected: selected,
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  vertical: context.space.base,
                ),
                child: Row(
                  children: <Widget>[
                    if (code != null) ...<Widget>[
                      TicketCode(code, active: !off),
                      SizedBox(width: context.space.base),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          MawzoonText(
                            item.title,
                            style: context.type.dishName,
                            color: off ? context.colors.inkFaint : null,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (item.subtitle.isNotEmpty)
                            MawzoonText(
                              item.subtitle,
                              style: context.type.caption,
                              color: context.colors.inkSoft,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (on != null && toggle != null)
            Switch(value: on, onChanged: toggle),
          // Wide keeps this in the pane.
          if (!wide && action != null)
            TextButton(
              key: const ValueKey<String>('offer.action'),
              onPressed: item.onAction,
              child: Text(action),
            ),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.item});

  final OfferItem item;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String? code = item.code;
    final bool? on = item.on;
    final ValueChanged<bool>? toggle = item.onToggle;
    final VoidCallback? edit = item.onEdit;
    final String? action = item.actionLabel;
    return OfficeCard(
      key: const ValueKey<String>('offer.detail'),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (code != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TicketCode(code, active: on ?? true),
              ),
            SizedBox(height: context.space.snug),
            MawzoonText(item.title, style: context.type.sectionTitle),
            SizedBox(height: context.space.snug),
            for (final (String label, String value) in item.facts)
              Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  vertical: context.space.tight,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: MawzoonText(
                        label,
                        style: context.type.caption,
                        color: context.colors.inkSoft,
                      ),
                    ),
                    Flexible(
                      child: MawzoonText(value, style: context.type.body),
                    ),
                  ],
                ),
              ),
            SizedBox(height: context.space.base),
            Wrap(
              spacing: context.space.snug,
              runSpacing: context.space.snug,
              children: <Widget>[
                if (edit != null)
                  OfficeChip(
                    key: const ValueKey<String>('offer.edit'),
                    label: ar ? 'تعديل' : 'Edit',
                    active: false,
                    onTap: edit,
                  ),
                if (on != null && toggle != null)
                  OfficeChip(
                    key: const ValueKey<String>('offer.toggle'),
                    label: on
                        ? (ar ? 'إيقاف' : 'Switch off')
                        : (ar ? 'تفعيل' : 'Switch on'),
                    active: false,
                    onTap: () => toggle(!on),
                  ),
                if (action != null && item.onAction != null)
                  OfficeChip(
                    key: const ValueKey<String>('offer.action'),
                    label: action,
                    active: false,
                    onTap: item.onAction!,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A coupon code as a torn ticket: dashed ember edge, muted once switched off.
class TicketCode extends StatelessWidget {
  /// Creates the ticket.
  const TicketCode(this.code, {required this.active, super.key});

  /// Latin letters and digits.
  final String code;

  /// Switched on.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Color tone = active ? context.colors.ember : context.colors.inkFaint;
    return CustomPaint(
      foregroundPainter: _DashedBorder(tone, context.space.radiusControl),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 150),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.base,
          vertical: context.space.snug,
        ),
        decoration: BoxDecoration(
          color: active ? officeWash(tone) : context.colors.track,
          borderRadius: context.space.controlRadius,
        ),
        child: Text(
          code,
          textDirection: TextDirection.ltr,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.type.macroUnit.copyWith(fontSize: 13, color: tone),
        ),
      ),
    );
  }
}

/// A dashed rounded rectangle. O(perimeter / dash).
class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color, this.radius);

  final Color color;
  final double radius;

  static const double _dash = 4;
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final Path outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final Paint pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in outline.computeMetrics()) {
      for (double at = 0; at < metric.length; at += _dash + _gap) {
        canvas.drawPath(metric.extractPath(at, at + _dash), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

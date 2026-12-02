import 'package:flutter/material.dart';

import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import 'manager_layout.dart';

/// One-of-N switch on a sunken track: the selected segment lifts. Replaces
/// rows of outlined chips, which read as N equal buttons. Scrolls sideways
/// when it doesn't fit.
class OfficeSegmented<T> extends StatelessWidget {
  /// Creates the switch.
  const OfficeSegmented({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
    super.key,
  });

  /// The choices, in order.
  final List<T> values;

  /// The current choice.
  final T selected;

  /// A choice's visible name.
  final String Function(T value) label;

  /// Called with a newly picked choice.
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: EdgeInsetsDirectional.all(context.space.micro),
          decoration: BoxDecoration(
            color: context.colors.structure,
            borderRadius: context.space.controlRadius,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final T value in values)
                _Segment(
                  label: label(value),
                  on: value == selected,
                  onTap: () {
                    if (value != selected) onSelected(value);
                  },
                ),
            ],
          ),
        ),
      );
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onTap,
        selected: on,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(
            minHeight: ManagerMetrics.touchTarget,
          ),
          alignment: Alignment.center,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.comfortable,
          ),
          decoration: BoxDecoration(
            color: on ? context.colors.porcelain : Colors.transparent,
            borderRadius:
                BorderRadius.circular(context.space.radiusControl - 3),
            boxShadow: on
                ? <BoxShadow>[
                    BoxShadow(
                      color: context.colors.ink.withValues(alpha: 0.08),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: MawzoonText(
            label,
            style: context.type.capsuleLabel,
            color: on ? context.colors.ink : context.colors.inkSoft,
            maxLines: 1,
          ),
        ),
      );
}

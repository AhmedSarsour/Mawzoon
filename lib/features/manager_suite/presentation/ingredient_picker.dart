import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/raw_ingredient.dart';
import 'manager_layout.dart';

/// Asks which ingredient, listed in the order the shelves are walked. Null if
/// dismissed.
Future<RawIngredient?> pickIngredient(
  BuildContext context, {
  required String title,
}) =>
    showDialog<RawIngredient>(
      context: context,
      builder: (BuildContext context) {
        final AppLanguage language = context.appLanguage;
        return SimpleDialog(
          backgroundColor: officeCardColor(context),
          title: MawzoonText(title, style: context.type.sectionTitle),
          children: <Widget>[
            for (final StorageArea area in StorageArea.values) ...<Widget>[
              Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: context.space.loose,
                  vertical: context.space.tight,
                ),
                child: MawzoonText(
                  area.label.resolve(language),
                  style: context.type.caption,
                  color: context.colors.inkFaint,
                ),
              ),
              for (final RawIngredient i in RawStore.inArea(area))
                TactileFeedbackWell(
                  key: ValueKey<String>('pick.${i.id}'),
                  onPressed: () => Navigator.of(context).pop(i),
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: ManagerMetrics.touchTarget,
                    ),
                    alignment: AlignmentDirectional.centerStart,
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: context.space.loose,
                    ),
                    child: MawzoonText(
                      i.name.resolve(language),
                      style: context.type.body,
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../curated_menu/data/signature_plate_catalog.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../domain/offer_copy.dart';
import '../domain/offers.dart';
import 'offer_widgets.dart';

/// A drop as the compiled menu knows it. The menu ships inside the app, so a
/// drop for a dish this build doesn't have resolves to null and stays hidden.
final class DropDish {
  /// Creates a resolved drop.
  const DropDish({
    required this.drop,
    required this.name,
    required this.asset,
    this.plate,
  });

  /// The server row.
  final DishDrop drop;

  /// What the guest reads.
  final LocalizedText name;

  /// Its photo, or null.
  final String? asset;

  /// The chef plate to open on, when the drop is (or sits in) one.
  final SignaturePlate? plate;
}

/// Resolves [drop] against the compiled menu: a chef plate by its id, or a
/// component (shown on the first chef plate that uses it).
DropDish? resolveDrop(DishDrop drop) {
  final SignaturePlate? plate = SignaturePlateCatalog.byId(drop.itemId);
  if (plate != null) {
    return DropDish(
      drop: drop,
      name: plate.name,
      asset: plate.imageAsset ?? plate.protein.imageAsset,
      plate: plate,
    );
  }
  final IngredientOption? option = MawzoonCatalog.optionById(drop.itemId);
  if (option == null) return null;
  SignaturePlate? within;
  for (final SignaturePlate p in SignaturePlateCatalog.all) {
    if (p.protein.id == option.id ||
        p.carb.id == option.id ||
        p.fiber.id == option.id) {
      within = p;
      break;
    }
  }
  return DropDish(
    drop: drop,
    name: option.name,
    asset: option.imageAsset,
    plate: within,
  );
}

/// "For you before everyone" (frame 3): a member's early look at a new dish.
/// Pops `true` when the guest taps to order it.
class EarlyAccessScreen extends StatelessWidget {
  /// Creates the screen.
  const EarlyAccessScreen({required this.dish, super.key});

  /// The dish.
  final DropDish dish;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            context.space.comfortable,
            context.space.base,
            context.space.comfortable,
            context.space.base,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(
                      t('لك قبل الجميع', 'For you, before everyone'),
                      style: context.type.capsuleLabel,
                      color: context.colors.carb,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: t('إغلاق', 'Close'),
                    icon: Icon(
                      Icons.close_rounded,
                      color: context.colors.inkSoft,
                    ),
                  ),
                ],
              ),
              MawzoonText(
                dish.name.resolve(language),
                style: context.type.display.copyWith(fontSize: 32),
              ),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    GlowOrb(color: context.colors.ember, size: 340),
                    if (dish.asset != null)
                      Breathing(
                        child: FoodCutout(dish.asset!, height: 320),
                      ),
                  ],
                ),
              ),
              MawzoonText(
                t('متاح لك الآن', 'Open to you now'),
                style: context.type.body.copyWith(fontSize: 16),
              ),
              MawzoonText(
                t(
                  'يُفتح للجميع ${weekdayTime(dish.drop.publicFrom, language)}',
                  'Opens to everyone ${weekdayTime(dish.drop.publicFrom, language)}',
                ),
                key: const ValueKey<String>('public-from'),
                style: context.type.body,
                color: context.colors.inkSoft,
              ),
              SizedBox(height: context.space.base),
              ShineCta(
                label: t('اطلبه من خطتك', 'Order it with your plan'),
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The small gold chip on home that opens [EarlyAccessScreen].
class EarlyAccessChip extends StatelessWidget {
  /// Creates the chip.
  const EarlyAccessChip({required this.onTap, super.key});

  /// Opens the screen.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String label = ar ? 'لك قبل الجميع' : 'Yours first';
    return TactileFeedbackWell(
      onPressed: onTap,
      semanticLabel: label,
      child: Container(
        constraints: BoxConstraints(minHeight: context.space.thumbTarget),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.base,
        ),
        decoration: BoxDecoration(
          borderRadius: context.space.pillRadius,
          color: context.colors.carb.withValues(alpha: 0.14),
          border: Border.all(color: context.colors.carb),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.auto_awesome, size: 16, color: context.colors.carb),
            SizedBox(width: context.space.snug),
            MawzoonText(
              label,
              style: context.type.capsuleLabel,
              color: context.colors.carb,
            ),
          ],
        ),
      ),
    );
  }
}

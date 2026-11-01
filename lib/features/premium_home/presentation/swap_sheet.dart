import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../../core/menu/plate_segment.dart';
import '../../../core/menu/stock_status.dart';
import '../../../ui_primitives/menu/menu_scope.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/mawzoon_brand.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../cart_checkout/domain/delivery_address.dart';
import '../../cart_checkout/domain/order_draft.dart';
import '../../plate_builder/domain/plate_selection.dart';

/// "عدّل المكوّنات": swap any of the three, the rest stays. The plate behind
/// updates live through [onChanged]; "تم" just closes.
///
/// The builder for the few who want it, out of the way of everyone who
/// doesn't (progressive disclosure).
Future<void> showSwapSheet(
  BuildContext context, {
  required PlateSelection selection,
  required ValueChanged<PlateSelection> onChanged,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.structure,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      showDragHandle: true,
      builder: (BuildContext context) =>
          SwapSheet(initial: selection, onChanged: onChanged),
    );

/// The sheet's body.
class SwapSheet extends StatefulWidget {
  /// Creates the sheet.
  const SwapSheet({required this.initial, required this.onChanged, super.key});

  /// The plate when the sheet opened.
  final PlateSelection initial;

  /// Called on every swap.
  final ValueChanged<PlateSelection> onChanged;

  @override
  State<SwapSheet> createState() => _SwapSheetState();
}

class _SwapSheetState extends State<SwapSheet> {
  late PlateSelection _selection = widget.initial;

  void _pick(IngredientOption option) {
    final PlateSelection next = _selection.select(option);
    if (next == _selection) return;
    setState(() => _selection = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final MenuAvailability availability = MenuScope.of(context).availability;
    final bool chosenOrderable = <IngredientOption?>[
      _selection.protein,
      _selection.carb,
      _selection.fiber,
    ].every((IngredientOption? o) => o != null && availability.canOrder(o.id));
    final String price = PriceBreakdown.forPlate(
      selection: _selection,
      mode: defaultFulfilment,
    ).total.format(language);
    final List<(PlateSegment, String, List<IngredientOption>)> rows =
        <(PlateSegment, String, List<IngredientOption>)>[
      (
        PlateSegment.protein,
        ar ? 'البروتين' : 'Protein',
        MawzoonCatalog.proteins
      ),
      (
        PlateSegment.smartCarb,
        ar ? 'الكربوهيدرات' : 'Carbs',
        MawzoonCatalog.carbs
      ),
      (
        PlateSegment.vitalFiber,
        ar ? 'الخضار' : 'Greens',
        MawzoonCatalog.fibers
      ),
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: context.space.base),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.screenGutter,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(
                      ar ? 'بدّل ما تريد' : 'Swap what you like',
                      style: context.type.sectionTitle,
                    ),
                  ),
                  MawzoonText(
                    ar ? 'الباقي يبقى كما هو' : 'the rest stays',
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
                ],
              ),
            ),
            for (final (
                  PlateSegment segment,
                  String title,
                  List<IngredientOption> options
                ) in rows) ...<Widget>[
              SizedBox(height: context.space.base),
              Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: context.space.screenGutter,
                ),
                child: MawzoonText(
                  title,
                  style: context.type.eyebrow,
                  color: context.colors.inkSoft,
                ),
              ),
              SizedBox(height: context.space.tight),
              SizedBox(
                height: 60,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: context.space.screenGutter,
                  ),
                  itemCount: options.length,
                  separatorBuilder: (_, __) =>
                      SizedBox(width: context.space.tight),
                  itemBuilder: (BuildContext context, int i) {
                    final IngredientOption option = options[i];
                    return _Chip(
                      option: option,
                      selected: _selection.optionFor(segment) == option,
                      orderable: availability.canOrder(option.id),
                      onTap: () => _pick(option),
                    );
                  },
                ),
              ),
            ],
            SizedBox(height: context.space.comfortable),
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.screenGutter,
              ),
              child: TactileFeedbackWell(
                onPressed:
                    chosenOrderable ? () => Navigator.of(context).pop() : null,
                enabled: chosenOrderable,
                semanticLabel: chosenOrderable
                    ? (ar ? 'تم، $price' : 'Done, $price')
                    : (ar
                        ? 'أحد اختياراتك نفد — بدّله'
                        : 'One pick sold out — swap it'),
                child: Container(
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: chosenOrderable
                        ? context.colors.olive
                        : context.colors.track,
                    borderRadius: context.space.pillRadius,
                  ),
                  child: MawzoonText(
                    chosenOrderable
                        ? (ar ? 'تم · $price' : 'Done · $price')
                        : (ar
                            ? 'أحد اختياراتك نفد — بدّله'
                            : 'One pick sold out — swap it'),
                    style: context.type.buttonLabel.copyWith(fontSize: 17),
                    color: chosenOrderable
                        ? context.colors.onOlive
                        : context.colors.inkSoft,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.option,
    required this.selected,
    required this.orderable,
    required this.onTap,
  });

  final IngredientOption option;
  final bool selected;
  final bool orderable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String name = option.name.resolve(context.appLanguage);
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String? asset = option.imageAsset;
    return TactileFeedbackWell(
      onPressed: orderable ? onTap : null,
      enabled: orderable,
      selected: selected,
      semanticLabel: orderable ? name : '$name، ${ar ? 'نفد' : 'sold out'}',
      child: Opacity(
        opacity: orderable ? 1 : 0.45,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
          decoration: BoxDecoration(
            color: selected
                ? MawzoonBrand.warmMaize.withValues(alpha: 0.16)
                : context.colors.structureElevated,
            borderRadius: context.space.pillRadius,
            border: Border.all(
              color:
                  selected ? MawzoonBrand.warmMaize : context.colors.hairline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 44,
                height: 44,
                child: asset == null
                    ? null
                    : Image(
                        image: ResizeImage(
                          AssetImage(asset),
                          width: (44 * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                        ),
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
              ),
              const SizedBox(width: 8),
              MawzoonText(
                orderable ? name : '$name · ${ar ? 'نفد' : 'sold out'}',
                style: context.type.capsuleLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

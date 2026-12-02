import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/measure/quantity.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/stock_status.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/mawzoon_colors.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/manager_suite_controller.dart';
import '../domain/office_help.dart';
import '../domain/plate_recipe.dart';
import '../domain/raw_ingredient.dart';
import '../domain/stock_entry.dart';
import '../domain/stock_summary.dart';
import 'ingredient_picker.dart';
import 'manager_layout.dart';
import 'office_page_header.dart';
import 'office_segmented.dart';
import 'office_widgets.dart';
import 'stock_count_screen.dart';
import 'stock_movement_dialog.dart';

export 'manager_layout.dart' show ManagerMetrics;

/// Which question the page is answering.
enum InventoryView {
  /// What can I not sell tonight?
  menu,

  /// What is on the shelf, and what do I need?
  store,
}

/// The stock board: what is on the shelf, and what it lets the kitchen sell.
///
/// A manager arrives with one of two questions, so it shows one answer at a
/// time under a three-number summary; tapping a number lists those dishes.
class InventoryScreen extends StatefulWidget {
  /// Creates the board.
  const InventoryScreen({required this.controller, super.key});

  /// The suite being managed.
  final ManagerSuiteController controller;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();

  /// The heading used by the calibrator.
  static Widget heading(
    BuildContext context,
    LocalizedText text, {
    String? trailing,
  }) =>
      Padding(
        padding: EdgeInsetsDirectional.only(bottom: context.space.base),
        child: Row(
          children: <Widget>[
            Flexible(
              child: MawzoonText(
                text.resolve(context.appLanguage),
                style: context.type.sectionTitle,
              ),
            ),
            if (trailing != null) ...<Widget>[
              SizedBox(width: context.space.snug),
              MawzoonText(
                trailing,
                style: context.type.tagLabel,
                color: context.colors.inkFaint,
              ),
            ],
          ],
        ),
      );
}

class _InventoryScreenState extends State<InventoryScreen> {
  InventoryView _view = InventoryView.store;

  /// The summary tile the dish list is narrowed to.
  StockBucket? _bucket;

  Future<void> _move(StockMovement movement, String title) async {
    final RawIngredient? ingredient =
        await pickIngredient(context, title: title);
    if (ingredient == null || !mounted) return;
    await showStockMovement(
      context,
      controller: widget.controller,
      ingredient: ingredient,
      initial: movement,
    );
  }

  /// A tile opens its dishes; tapping the open one shows them all again.
  void _tapBucket(StockBucket bucket) => setState(() {
        final bool same = _view == InventoryView.menu && _bucket == bucket;
        _view = InventoryView.menu;
        _bucket = same ? null : bucket;
      });

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final String receive = t('استلام بضاعة', 'Receive stock');
    final String waste = t('تسجيل تالف', 'Record a write-off');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OfficePageHeader(
          title: t('المخزون', 'Inventory'),
          help: OfficeHelpPage.inventory,
          trailing: <Widget>[
            OfficeSegmented<InventoryView>(
              values: InventoryView.values,
              selected: _view,
              label: (InventoryView v) => switch (v) {
                InventoryView.menu => t('ما يمكن بيعه', 'What can be sold'),
                InventoryView.store => t('المخزون', 'On the shelf'),
              },
              onSelected: (InventoryView v) => setState(() {
                _view = v;
                _bucket = null;
              }),
            ),
            OfficeMenuButton(
              key: const ValueKey<String>('inventory.more'),
              actions: <OfficeMenuAction>[
                OfficeMenuAction(
                  key: const ValueKey<String>('inventory.receive'),
                  label: receive,
                  icon: Icons.local_shipping_outlined,
                  onTap: () => _move(StockMovement.delivery, receive),
                ),
                OfficeMenuAction(
                  key: const ValueKey<String>('inventory.writeOff'),
                  label: waste,
                  icon: Icons.delete_outline,
                  onTap: () => _move(StockMovement.writeOff, waste),
                ),
              ],
            ),
            OfficePrimaryButton(
              label: t('ابدأ الجرد', 'Start count'),
              icon: Icons.assignment_turned_in_outlined,
              onPressed: () => showStockCount(context, widget.controller),
            ),
          ],
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (BuildContext context, _) => SingleChildScrollView(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.space.comfortable,
                0,
                context.space.comfortable,
                context.space.section,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _Summary(
                    controller: widget.controller,
                    selected: _view == InventoryView.menu ? _bucket : null,
                    onTap: _tapBucket,
                  ),
                  SizedBox(height: context.space.comfortable),
                  if (_view == InventoryView.menu)
                    _MenuPanel(controller: widget.controller, bucket: _bucket)
                  else
                    _StorePanel(controller: widget.controller),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Every dish with a recipe, so with a count behind it.
List<IngredientOption> _countedDishes(ManagerSuiteController controller) =>
    controller.book.all
        .where(
          (IngredientOption o) => MawzoonRecipes.forComponent(o.id) != null,
        )
        .toList();

/// Good / low / out, as three numbers the eye can read without the list.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.controller,
    required this.selected,
    required this.onTap,
  });

  final ManagerSuiteController controller;
  final StockBucket? selected;
  final ValueChanged<StockBucket> onTap;

  @override
  Widget build(BuildContext context) {
    final List<IngredientOption> dishes = _countedDishes(controller);
    int count(StockBucket b) => dishes
        .where(
          (IngredientOption o) =>
              bucketOf(controller.availability.statusOf(o.id)) == b,
        )
        .length;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final StockBucket b in StockBucket.values) ...<Widget>[
            if (b != StockBucket.values.first)
              SizedBox(width: context.space.snug),
            Expanded(
              child: _SummaryTile(
                bucket: b,
                count: count(b),
                selected: b == selected,
                onTap: () => onTap(b),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.bucket,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final StockBucket bucket;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Tinted only when there is something in it: an all-clear stays quiet.
    final Color? tone = count == 0
        ? null
        : switch (bucket) {
            StockBucket.good => null,
            StockBucket.low => context.colors.carb,
            StockBucket.out => context.colors.protein,
          };
    final String caption = bucketCaption(bucket, count, context.appLanguage);
    return TactileFeedbackWell(
      key: ValueKey<String>('stock.${bucket.name}'),
      onPressed: onTap,
      selected: selected,
      semanticLabel: '$count $caption',
      child: Container(
        padding: EdgeInsetsDirectional.all(context.space.base),
        decoration: BoxDecoration(
          color: tone == null
              ? officeCardColor(context)
              : Color.alphaBlend(officeWash(tone), officeCardColor(context)),
          borderRadius: context.space.surfaceRadius,
          border: Border.all(
            color: selected ? context.colors.ember : context.colors.hairline,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '$count',
              textDirection: TextDirection.ltr,
              style: context.type.macroFigure.copyWith(
                color: tone ?? context.colors.ink,
              ),
            ),
            MawzoonText(
              caption,
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          ],
        ),
      ),
    );
  }
}

/// What the menu can sell tonight.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({required this.controller, required this.bucket});

  final ManagerSuiteController controller;
  final StockBucket? bucket;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final MenuAvailability availability = controller.availability;

    // Scarcest first. A manager opening this wants the problems, and a list in
    // menu order buries them under nine dishes that are fine.
    final List<IngredientOption> menu = _countedDishes(controller)
        .where(
          (IngredientOption o) =>
              bucket == null ||
              bucketOf(availability.statusOf(o.id)) == bucket,
        )
        .toList()
      ..sort((IngredientOption a, IngredientOption b) {
        final int left = availability.statusOf(a.id).portionsRemaining;
        final int right = availability.statusOf(b.id).portionsRemaining;
        return left.compareTo(right);
      });

    if (menu.isEmpty) {
      return OfficeCard(
        child: MawzoonText(
          language == AppLanguage.arabic
              ? 'لا أصناف في هذه المجموعة'
              : 'No dishes in this group',
          style: context.type.body,
          color: context.colors.inkSoft,
        ),
      );
    }
    return OfficeList(
      rows: <Widget>[
        for (final IngredientOption option in menu)
          _ComponentRow(
            option: option,
            status: availability.statusOf(option.id),
            constraint: controller.ledger.bindingConstraintFor(
              option.id,
              portions: controller.book,
            ),
            language: language,
            onToggleOff: () => controller.setForcedOff(
              option.id,
              off: !controller.ledger.forcedOff.contains(option.id),
            ),
            forcedOff: controller.ledger.forcedOff.contains(option.id),
          ),
      ],
    );
  }
}

/// One dish and how many of it the store can still make.
class _ComponentRow extends StatelessWidget {
  const _ComponentRow({
    required this.option,
    required this.status,
    required this.constraint,
    required this.language,
    required this.onToggleOff,
    required this.forcedOff,
  });

  final IngredientOption option;
  final StockStatus status;
  final RawIngredient? constraint;
  final AppLanguage language;
  final VoidCallback onToggleOff;
  final bool forcedOff;

  /// The tone for a status, reusing the plate's own macro palette rather than
  /// inventing a third traffic-light scheme for the back office.
  static Color toneFor(StockStatus status, MawzoonColors colors) =>
      switch (status) {
        InStock() => colors.fiber,
        RunningLow() => colors.carb,
        SoldOut() => colors.protein,
      };

  @override
  Widget build(BuildContext context) {
    final Color tone = toneFor(status, context.colors);
    final SoldOutReason? reason =
        status is SoldOut ? (status as SoldOut).reason : null;

    return Container(
      constraints: const BoxConstraints(
        minHeight: ManagerMetrics.touchTarget,
      ),
      padding: EdgeInsetsDirectional.all(context.space.base),
      child: Row(
        children: <Widget>[
          Container(
            width: 4,
            height: 34,
            decoration: BoxDecoration(
              color: tone,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          SizedBox(width: context.space.base),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                MawzoonText(
                  option.name.resolve(language),
                  style: context.type.dishName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (reason != null)
                  MawzoonText(
                    // A manager is owed the reason, not just the state. "Off"
                    // is not actionable; "off because of the parsley" is.
                    constraint != null &&
                            reason == SoldOutReason.belowSafetyBuffer
                        ? '${reason.note.resolve(language)} · '
                            '${constraint!.name.resolve(language)}'
                        : reason.note.resolve(language),
                    style: context.type.tagLabel,
                    color: context.colors.inkFaint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          SizedBox(width: context.space.snug),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              '${status.portionsRemaining}',
              style: context.type.macroFigure.copyWith(color: tone),
            ),
          ),
          SizedBox(width: context.space.base),
          TactileFeedbackWell(
            onPressed: onToggleOff,
            selected: forcedOff,
            semanticLabel: forcedOff
                ? '${option.name.resolve(language)}, put back on'
                : '${option.name.resolve(language)}, take off',
            child: Container(
              constraints: const BoxConstraints(
                minWidth: ManagerMetrics.touchTarget,
                minHeight: ManagerMetrics.touchTarget,
              ),
              alignment: Alignment.center,
              child: Icon(
                forcedOff
                    ? Icons.play_circle_outline_rounded
                    : Icons.pause_circle_outline_rounded,
                color:
                    forcedOff ? context.colors.ember : context.colors.inkFaint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What is on the shelf, one column per storage area.
class _StorePanel extends StatelessWidget {
  const _StorePanel({required this.controller});

  final ManagerSuiteController controller;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final int columns = (box.maxWidth / ManagerLayout.storeColumnMinWidth)
            .floor()
            .clamp(1, StorageArea.values.length);
        final double gap = context.space.base;
        final double width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: context.space.comfortable,
          children: <Widget>[
            for (final StorageArea area in StorageArea.values)
              SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        bottom: context.space.snug,
                      ),
                      child: MawzoonText(
                        area.label.resolve(language),
                        style: context.type.capsuleLabel,
                        color: context.colors.inkSoft,
                      ),
                    ),
                    for (final RawIngredient ingredient
                        in RawStore.inArea(area))
                      _StockCard(
                        ingredient: ingredient,
                        onHand: controller.ledger.onHand(ingredient),
                        status: ingredientStatus(
                          controller.ledger,
                          ingredient,
                          portions: controller.book,
                        ),
                        onPressed: () => showStockMovement(
                          context,
                          controller: controller,
                          ingredient: ingredient,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One ingredient: the amount, and how far it goes. No gauge: nothing records
/// what a full shelf is.
class _StockCard extends StatelessWidget {
  const _StockCard({
    required this.ingredient,
    required this.onHand,
    required this.status,
    required this.onPressed,
  });

  final RawIngredient ingredient;
  final Quantity onHand;
  final StockStatus? status;

  /// Opens the delivery / write-off / count dialog for this ingredient.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final StockStatus? s = status;
    final String? line = s == null ? null : ingredientStatusText(s, language);
    final Color? tone = switch (s) {
      RunningLow() => context.colors.carb,
      SoldOut() => context.colors.protein,
      InStock() || null => null,
    };
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
      child: TactileFeedbackWell(
        onPressed: onPressed,
        semanticLabel: '${ingredient.name.resolve(language)}, '
            '${onHand.format(language)}'
            '${line == null ? '' : ', $line'}',
        child: Container(
          constraints:
              const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
          padding: EdgeInsetsDirectional.all(context.space.base),
          decoration: BoxDecoration(
            color: s is SoldOut
                ? Color.alphaBlend(
                    officeWash(context.colors.protein),
                    officeCardColor(context),
                  )
                : officeCardColor(context),
            borderRadius: context.space.controlRadius,
            border: Border.all(color: context.colors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: MawzoonText(
                      ingredient.name.resolve(language),
                      style: context.type.dishName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: context.space.snug),
                  Directionality(
                    // A measurement is a Latin expression even in an Arabic
                    // sentence: "12.4 kg" must not be reordered.
                    textDirection: TextDirection.ltr,
                    child: Text(
                      onHand.format(language),
                      style: context.type.macroUnit.copyWith(
                        fontSize: 12,
                        color: onHand.isZero
                            ? context.colors.protein
                            : context.colors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              if (line != null)
                MawzoonText(
                  line,
                  style: context.type.caption,
                  color: tone ?? context.colors.inkFaint,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

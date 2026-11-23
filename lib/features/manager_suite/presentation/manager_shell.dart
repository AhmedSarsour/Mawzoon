import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/manager_suite_controller.dart';
import '../domain/customer_erasure.dart';
import '../domain/office.dart';
import '../domain/offers_admin.dart';
import 'inventory_screen.dart';
import 'office_activity_screen.dart';
import 'office_customers_screen.dart';
import 'office_orders_screen.dart';
import 'office_today_screen.dart';
import 'offers_admin_screen.dart';
import 'recipe_calibrator_screen.dart';

/// The two halves of the back office.
enum ManagerTab {
  /// The day's money and the leak. Managers only; their first tab.
  today(label: LocalizedText(ar: 'اليوم', en: 'Today')),

  /// Every order and who handled it. Managers only.
  orders(label: LocalizedText(ar: 'الطلبات', en: 'Orders')),

  /// Who comes back. Managers only.
  customers(label: LocalizedText(ar: 'الزبائن', en: 'Customers')),

  /// Who changed what. Managers only.
  activity(label: LocalizedText(ar: 'السجل', en: 'Activity')),

  /// What the store holds and what the menu can sell.
  inventory(label: LocalizedText(ar: 'المخزون', en: 'Inventory')),

  /// What the kitchen has measured.
  recipes(label: LocalizedText(ar: 'المقادير', en: 'Recipes')),

  /// Coupons, plans, held-back dishes and refunds. Managers only.
  offers(label: LocalizedText(ar: 'العروض', en: 'Offers'));

  const ManagerTab({required this.label});

  /// The tab's name.
  final LocalizedText label;

  /// Whether only a manager sees it (the server refuses anyone else anyway).
  bool get managerOnly => switch (this) {
        ManagerTab.inventory || ManagerTab.recipes => false,
        _ => true,
      };
}

/// The manager suite.
///
/// Inventory opens first. A manager reaching for this on a Tuesday evening is
/// almost always asking what they can still sell, not re-measuring a recipe —
/// and the screen that answers the common question should not be the one
/// behind a tab.
class ManagerShell extends StatefulWidget {
  /// Creates the shell.
  const ManagerShell({
    required this.controller,
    super.key,
    this.initialTab,
    this.offers,
    this.office,
    this.offerSettings,
    this.eraser,
  });

  /// Erases a customer who asked by email (Customers tab). Null: no button.
  final CustomerEraser? eraser;

  /// The owner's numbers. Null: no Today/Orders/Customers/Activity tabs. With
  /// it they appear only for a manager, and Today opens first.
  final OfficeGateway? office;

  /// Reads and writes the deal values (Offers tab). Null: no settings editor.
  final OfferSettingsAdmin? offerSettings;

  /// The suite being managed.
  final ManagerSuiteController controller;

  /// The offers tools. Null: no Offers tab. With it, the tab appears only if
  /// the account is a manager (the server checks every write regardless).
  final OffersAdmin? offers;

  /// Which half to open on. Defaults to inventory.
  final ManagerTab? initialTab;

  @override
  State<ManagerShell> createState() => _ManagerShellState();
}

class _ManagerShellState extends State<ManagerShell> {
  /// The tab the guest picked; null until then, so a manager's default can
  /// settle once the server has said they are one.
  ManagerTab? _picked;

  /// Whether to show the Offers tab; settled once, by asking the server.
  bool _isManager = false;

  @override
  void initState() {
    super.initState();
    final OffersAdmin? offers = widget.offers;
    if (offers != null) {
      offers.isManager().then((bool yes) {
        if (mounted && yes) setState(() => _isManager = true);
      });
    }
  }

  bool _shown(ManagerTab tab) {
    if (!tab.managerOnly) return true;
    if (!_isManager) return false;
    return switch (tab) {
      ManagerTab.offers => widget.offers != null,
      _ => widget.office != null,
    };
  }

  ManagerTab get _tab {
    final ManagerTab? want = _picked ?? widget.initialTab;
    if (want != null && _shown(want)) return want;
    return _shown(ManagerTab.today) ? ManagerTab.today : ManagerTab.inventory;
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<ManagerTab> tabs = <ManagerTab>[
      for (final ManagerTab tab in ManagerTab.values)
        if (_shown(tab)) tab,
    ];
    final ManagerTab current = _tab;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.all(context.space.comfortable),
              child: Row(
                children: <Widget>[
                  MawzoonText(
                    language == AppLanguage.arabic ? 'الإدارة' : 'Back office',
                    style: context.type.display,
                  ),
                  // Seven tabs don't fit a narrow screen: they scroll.
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final ManagerTab tab in tabs) ...<Widget>[
                            SizedBox(width: context.space.snug),
                            _TabChip(
                              tab: tab,
                              active: tab == current,
                              onPressed: () => setState(() => _picked = tab),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: switch (current) {
                ManagerTab.today => OfficeTodayScreen(office: widget.office!),
                ManagerTab.orders => OfficeOrdersScreen(office: widget.office!),
                ManagerTab.customers =>
                  OfficeCustomersScreen(
                    office: widget.office!,
                    eraser: widget.eraser,
                  ),
                ManagerTab.activity =>
                  OfficeActivityScreen(office: widget.office!),
                ManagerTab.inventory => InventoryScreen(
                    controller: widget.controller,
                  ),
                ManagerTab.recipes => RecipeCalibratorScreen(
                    controller: widget.controller,
                  ),
                ManagerTab.offers => OffersAdminScreen(
                    admin: widget.offers!,
                    settings: widget.offerSettings,
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.tab,
    required this.active,
    required this.onPressed,
  });

  final ManagerTab tab;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;

    return TactileFeedbackWell(
      onPressed: onPressed,
      selected: active,
      semanticLabel: tab.label.resolve(language),
      child: Container(
        constraints: const BoxConstraints(
          minHeight: ManagerMetrics.touchTarget,
        ),
        alignment: Alignment.center,
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.comfortable,
        ),
        decoration: BoxDecoration(
          color: active ? context.colors.structureElevated : Colors.transparent,
          borderRadius: context.space.pillRadius,
          border: Border.all(
            color: active ? context.colors.ember : context.colors.hairline,
          ),
        ),
        child: MawzoonText(
          tab.label.resolve(language),
          style: context.type.buttonLabel,
          color: active ? context.colors.ink : context.colors.inkFaint,
        ),
      ),
    );
  }
}

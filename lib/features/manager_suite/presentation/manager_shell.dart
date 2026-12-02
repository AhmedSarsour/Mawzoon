import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../application/manager_suite_controller.dart';
import '../domain/attention.dart';
import '../domain/attention_copy.dart';
import '../domain/customer_erasure.dart';
import '../domain/help_seen_store.dart';
import '../domain/manager_navigation.dart';
import '../domain/office.dart';
import '../domain/offers_admin.dart';
import 'inventory_screen.dart';
import 'manager_layout.dart';
import 'office_activity_screen.dart';
import 'office_customers_screen.dart';
import 'office_help_ui.dart';
import 'office_orders_screen.dart';
import 'office_segmented.dart';
import 'office_today_screen.dart';
import 'offers_admin_screen.dart';
import 'recipe_calibrator_screen.dart';

export '../domain/manager_navigation.dart'
    show CompactDestination, ManagerGroup, ManagerTab, OffersSection;

/// The manager suite.
///
/// Wide (≥ [ManagerLayout.railBreakpoint]): a side rail of three named
/// groups. Narrow: a bottom bar of up to four slots, sibling pages in a
/// switch at the top. Seven equal tabs asked for a 7-way choice on every
/// visit (Hick's Law); groups let the eye pick a chunk, then an item.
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
    this.helpSeen,
  });

  /// Remembers which pages' "?" were seen. Null (tests, demos): no glow.
  final HelpSeenStore? helpSeen;

  /// Erases a customer who asked by email (Customers page). Null: no button.
  final CustomerEraser? eraser;

  /// The owner's numbers. Null: no Today/Orders/Customers/Activity. With it
  /// they appear only for a manager, and Today opens first.
  final OfficeGateway? office;

  /// Reads and writes the deal values. Null: no "Deal values" section.
  final OfferSettingsAdmin? offerSettings;

  /// The suite being managed.
  final ManagerSuiteController controller;

  /// The offers tools. Null: no Offers page. With it, the page appears only
  /// if the account is a manager (the server checks every write regardless).
  final OffersAdmin? offers;

  /// Which page to open on. Defaults to Today for a manager, else Inventory.
  final ManagerTab? initialTab;

  @override
  State<ManagerShell> createState() => _ManagerShellState();
}

class _ManagerShellState extends State<ManagerShell> {
  /// The page the manager picked; null until then, so a manager's default
  /// can settle once the server has said they are one.
  ManagerTab? _picked;

  /// The Offers part showing.
  OffersSection _offersSection = OffersSection.coupons;

  /// Whether the server said "manager". Settled once; an error means no.
  bool _isManager = false;

  /// The filter an alert asked Orders to open on; cleared by any other move.
  OrderFilter? _ordersFilter;

  /// Today's unpaid orders, for the badge on Orders.
  int _unpaid = 0;
  int _badgeGen = 0;

  @override
  void initState() {
    super.initState();
    final OffersAdmin? offers = widget.offers;
    if (offers != null) {
      offers.isManager().then(
        (bool yes) {
          if (!mounted || !yes) return;
          setState(() => _isManager = true);
          _refreshBadge();
        },
        // A failed check shows nothing more than a non-manager sees.
        onError: (Object _) {},
      );
    }
  }

  List<ManagerTab> get _visible => visibleTabs(
        isManager: _isManager,
        hasOffice: widget.office != null,
        hasOffers: widget.offers != null,
      );

  List<OffersSection> get _sections =>
      visibleOffersSections(hasSettings: widget.offerSettings != null);

  OffersSection get _section =>
      _sections.contains(_offersSection) ? _offersSection : _sections.first;

  /// Read once the account is known to be a manager, then each time Orders is
  /// left (that is when the count has most likely changed). A failed read
  /// keeps the last figure.
  Future<void> _refreshBadge() async {
    final OfficeGateway? office = widget.office;
    if (office == null) return;
    final int gen = ++_badgeGen;
    final (DateTime from, DateTime to) = OfficeRange.today.span(DateTime.now());
    OfficeSummary? summary;
    try {
      summary = await office.summary(from, to);
    } on Object {
      return;
    }
    if (!mounted || gen != _badgeGen || summary == null) return;
    final int unpaid = summary.current.unpaidOrders;
    setState(() => _unpaid = unpaid);
  }

  /// Every move between pages goes through here.
  void _go(ManagerTab tab, {OffersSection? section, OrderFilter? filter}) {
    final ManagerTab before = resolveTab(
      visible: _visible,
      picked: _picked,
      initial: widget.initialTab,
    );
    setState(() {
      _picked = tab;
      _offersSection = section ?? _offersSection;
      _ordersFilter = filter;
    });
    if (before == ManagerTab.orders && tab != ManagerTab.orders) {
      _refreshBadge();
    }
  }

  void _pickSection(OffersSection section) =>
      _go(ManagerTab.offers, section: section);

  @override
  Widget build(BuildContext context) {
    final List<ManagerTab> visible = _visible;
    final ManagerTab current = resolveTab(
      visible: visible,
      picked: _picked,
      initial: widget.initialTab,
    );
    final Widget page = KeyedSubtree(
      key: ValueKey<ManagerTab>(current),
      child: _page(current),
    );

    return OfficeHelpScope(
      store: widget.helpSeen,
      child: _scaffold(context, visible, current, page),
    );
  }

  Widget _scaffold(
    BuildContext context,
    List<ManagerTab> visible,
    ManagerTab current,
    Widget page,
  ) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final bool wide = box.maxWidth >= ManagerLayout.railBreakpoint;
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ListenableBuilder(
                  listenable: widget.controller,
                  builder: (BuildContext context, _) => _Rail(
                    visible: visible,
                    current: current,
                    sections: _sections,
                    section: _section,
                    inventoryDot:
                        stockNeedsAttention(widget.controller.availability),
                    unpaid: _unpaid,
                    onTab: _go,
                    onSection: _pickSection,
                  ),
                ),
                Expanded(
                  child: SafeArea(
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        top: context.space.base,
                      ),
                      child: page,
                    ),
                  ),
                ),
              ],
            );
          }
          return _Compact(
            visible: visible,
            current: current,
            sections: _sections,
            section: _section,
            unpaid: _unpaid,
            onTab: _go,
            onSection: _pickSection,
            page: page,
          );
        },
      ),
    );
  }

  Widget _page(ManagerTab tab) => switch (tab) {
        ManagerTab.today => OfficeTodayScreen(
            office: widget.office!,
            controller: widget.controller,
            offers: _isManager ? widget.offers : null,
            onNavigate: _go,
          ),
        ManagerTab.orders => OfficeOrdersScreen(
            office: widget.office!,
            initialFilter: _ordersFilter,
          ),
        ManagerTab.customers => OfficeCustomersScreen(
            office: widget.office!,
            eraser: widget.eraser,
          ),
        ManagerTab.activity => OfficeActivityScreen(office: widget.office!),
        ManagerTab.inventory => InventoryScreen(controller: widget.controller),
        ManagerTab.recipes =>
          RecipeCalibratorScreen(controller: widget.controller),
        ManagerTab.offers => OffersAdminScreen(
            admin: widget.offers!,
            settings: widget.offerSettings,
            section: _section,
          ),
      };
}

/// The icon for a page. Outlined: the selected one is told apart by colour
/// and its lifted row, not by a heavier glyph.
IconData _iconFor(ManagerTab tab) => switch (tab) {
      ManagerTab.today => Icons.insights_outlined,
      ManagerTab.orders => Icons.receipt_long_outlined,
      ManagerTab.customers => Icons.people_outline,
      ManagerTab.activity => Icons.history,
      ManagerTab.inventory => Icons.inventory_2_outlined,
      ManagerTab.recipes => Icons.scale_outlined,
      ManagerTab.offers => Icons.local_offer_outlined,
    };

IconData _iconForSlot(CompactDestination d) => switch (d) {
      CompactDestination.store => Icons.insights_outlined,
      CompactDestination.orders => Icons.receipt_long_outlined,
      CompactDestination.kitchen => Icons.inventory_2_outlined,
      CompactDestination.growth => Icons.local_offer_outlined,
    };

// ── Wide: the rail ────────────────────────────────────────────────────────────

class _Rail extends StatelessWidget {
  const _Rail({
    required this.visible,
    required this.current,
    required this.sections,
    required this.section,
    required this.inventoryDot,
    required this.unpaid,
    required this.onTab,
    required this.onSection,
  });

  final List<ManagerTab> visible;
  final ManagerTab current;
  final List<OffersSection> sections;
  final OffersSection section;
  final bool inventoryDot;
  final int unpaid;
  final ValueChanged<ManagerTab> onTab;
  final ValueChanged<OffersSection> onSection;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<ManagerGroup> groups = visibleGroups(visible);
    // One group is no choice: its name would only be noise.
    final bool named = groups.length > 1;

    Widget item(ManagerTab tab) => _RailItem(
          icon: _iconFor(tab),
          label: tab.label.resolve(language),
          selected: tab == current,
          dot: tab == ManagerTab.inventory && inventoryDot,
          badge: tab == ManagerTab.orders ? unpaid : 0,
          onTap: () => onTab(tab),
        );

    return Container(
      width: ManagerLayout.railWidth,
      decoration: BoxDecoration(
        color: context.colors.structure,
        border: BorderDirectional(
          end: BorderSide(color: context.colors.hairline),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            context.space.base,
            context.space.loose,
            context.space.base,
            context.space.comfortable,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _Brand(),
              SizedBox(height: context.space.base),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: <Widget>[
                    for (final ManagerGroup group in groups) ...<Widget>[
                      if (named) _GroupLabel(group.label.resolve(language)),
                      for (final ManagerTab tab in visible)
                        if (tab.group == group) ...<Widget>[
                          item(tab),
                          if (tab == ManagerTab.offers &&
                              current == ManagerTab.offers)
                            _SubItems(
                              sections: sections,
                              selected: section,
                              onTap: onSection,
                            ),
                        ],
                    ],
                  ],
                ),
              ),
              if (visible.contains(ManagerTab.activity)) ...<Widget>[
                Divider(color: context.colors.hairline, height: 1),
                SizedBox(height: context.space.snug),
                item(ManagerTab.activity),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: context.space.base),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.ink,
              borderRadius:
                  BorderRadius.circular(context.space.radiusControl - 1),
            ),
            child: CustomPaint(
              size: const Size.square(16),
              painter: _MarkPainter(<Color>[
                context.colors.protein,
                context.colors.carb,
                context.colors.fiber,
              ]),
            ),
          ),
          SizedBox(width: context.space.base),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  language == AppLanguage.arabic ? 'موزون' : 'Mawzoon',
                  style: context.type.sectionTitle,
                  maxLines: 1,
                ),
                MawzoonText(
                  language == AppLanguage.arabic ? 'الإدارة' : 'Back office',
                  style: context.type.caption,
                  color: context.colors.inkSoft,
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The brand's three-part plate, as a tiny pie: 40 / 35 / 25.
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.colors);

  final List<Color> colors;

  static const List<double> _shares = <double>[0.40, 0.35, 0.25];

  @override
  void paint(Canvas canvas, Size size) {
    final Rect r = Offset.zero & size;
    double start = -math.pi / 2;
    for (int i = 0; i < _shares.length; i++) {
      final double sweep = _shares[i] * 2 * math.pi;
      canvas.drawArc(r, start, sweep, true, Paint()..color = colors[i]);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.colors != colors;
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          context.space.base,
          context.space.comfortable,
          context.space.base,
          context.space.tight,
        ),
        child: MawzoonText(
          text,
          style: context.type.caption,
          color: context.colors.inkFaint,
          maxLines: 1,
        ),
      );
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.dot = false,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool dot;

  /// Unpaid orders; 0 shows nothing.
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onTap,
        selected: selected,
        semanticLabel: _badged(context, label, badge),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints:
              const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.base,
          ),
          decoration: BoxDecoration(
            color: selected ? context.colors.porcelain : Colors.transparent,
            borderRadius: context.space.controlRadius,
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: context.colors.ink.withValues(alpha: 0.05),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                icon,
                size: 20,
                color: selected ? context.colors.ember : context.colors.inkSoft,
              ),
              SizedBox(width: context.space.base),
              Expanded(
                child: MawzoonText(
                  label,
                  style: context.type.body.copyWith(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  color: selected ? context.colors.ink : context.colors.inkSoft,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badge > 0) _Badge(badge),
              if (dot)
                Container(
                  key: const ValueKey<String>('rail-inventory-dot'),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: context.colors.protein,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      );
}

/// A tab's name for a screen reader, with what its badge counts.
String _badged(BuildContext context, String label, int unpaid) {
  if (unpaid <= 0) return label;
  final AttentionText words = describeAttention(
    UnpaidAttention(unpaid),
    context.appLanguage,
    now: DateTime.now(),
  );
  return '$label, ${words.title}';
}

/// The unpaid count, so Orders doesn't have to be opened to be checked.
class _Badge extends StatelessWidget {
  const _Badge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey<String>('orders-badge'),
        constraints: const BoxConstraints(minWidth: 22, minHeight: 20),
        padding: EdgeInsetsDirectional.symmetric(horizontal: context.space.snug),
        decoration: BoxDecoration(
          // Opaque under the wash: on the bottom bar it sits over an icon.
          color: Color.alphaBlend(
            officeWash(context.colors.ember),
            context.colors.structure,
          ),
          borderRadius: context.space.pillRadius,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            '$count',
            textDirection: TextDirection.ltr,
            style: context.type.macroUnit.copyWith(
              fontSize: 11.5,
              color: context.colors.ember,
            ),
          ),
        ),
      );
}

/// Offers' parts, under Offers while it is open. A thin line on the start
/// side ties them to their parent; the picked one thickens it in ember.
class _SubItems extends StatelessWidget {
  const _SubItems({
    required this.sections,
    required this.selected,
    required this.onTap,
  });

  final List<OffersSection> sections;
  final OffersSection selected;
  final ValueChanged<OffersSection> onTap;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: context.space.loose,
        top: context.space.micro,
        bottom: context.space.tight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final OffersSection s in sections)
            TactileFeedbackWell(
              onPressed: () => onTap(s),
              selected: s == selected,
              semanticLabel: s.label.resolve(language),
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: ManagerMetrics.touchTarget,
                ),
                alignment: AlignmentDirectional.centerStart,
                padding: EdgeInsetsDirectional.only(
                  start: context.space.comfortable,
                ),
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(
                      color: s == selected
                          ? context.colors.ember
                          : context.colors.hairline,
                      width: s == selected ? 2 : 1,
                    ),
                  ),
                ),
                child: MawzoonText(
                  s.label.resolve(language),
                  style: context.type.capsuleLabel,
                  color: s == selected
                      ? context.colors.ink
                      : context.colors.inkSoft,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Narrow: bottom bar + sibling switch ───────────────────────────────────────

class _Compact extends StatelessWidget {
  const _Compact({
    required this.visible,
    required this.current,
    required this.sections,
    required this.section,
    required this.unpaid,
    required this.onTab,
    required this.onSection,
    required this.page,
  });

  final List<ManagerTab> visible;
  final ManagerTab current;
  final List<OffersSection> sections;
  final OffersSection section;
  final int unpaid;
  final ValueChanged<ManagerTab> onTab;
  final ValueChanged<OffersSection> onSection;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<CompactDestination> slots = visibleDestinations(visible);
    final CompactDestination slot = CompactDestination.of(current);
    final List<ManagerTab> siblings = <ManagerTab>[
      for (final ManagerTab t in slot.tabs)
        if (visible.contains(t)) t,
    ];

    final Widget? switcher = current == ManagerTab.offers
        ? OfficeSegmented<OffersSection>(
            values: sections,
            selected: section,
            label: (OffersSection s) => s.label.resolve(language),
            onSelected: onSection,
          )
        : siblings.length > 1
            ? OfficeSegmented<ManagerTab>(
                values: siblings,
                selected: current,
                label: (ManagerTab t) => t.label.resolve(language),
                onSelected: onTab,
              )
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SafeArea(
            bottom: slots.length <= 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (switcher != null)
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      context.space.comfortable,
                      context.space.base,
                      context.space.comfortable,
                      context.space.snug,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: switcher,
                    ),
                  ),
                Expanded(child: page),
              ],
            ),
          ),
        ),
        // One slot is no choice: no bar.
        if (slots.length > 1)
          _BottomBar(
            slots: slots,
            current: slot,
            unpaid: unpaid,
            onTap: (CompactDestination d) {
              if (d == slot) return;
              // Land on the slot's first visible page.
              onTab(d.tabs.firstWhere(visible.contains));
            },
          ),
      ],
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.slots,
    required this.current,
    required this.unpaid,
    required this.onTap,
  });

  final List<CompactDestination> slots;
  final CompactDestination current;
  final int unpaid;
  final ValueChanged<CompactDestination> onTap;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.structure,
        border: Border(top: BorderSide(color: context.colors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsetsDirectional.all(context.space.snug),
          child: Row(
            children: <Widget>[
              for (final CompactDestination d in slots)
                Expanded(
                  child: TactileFeedbackWell(
                    onPressed: () => onTap(d),
                    selected: d == current,
                    semanticLabel: _badged(
                      context,
                      d.label.resolve(language),
                      d == CompactDestination.orders ? unpaid : 0,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Stack(
                            clipBehavior: Clip.none,
                            children: <Widget>[
                              Icon(
                                _iconForSlot(d),
                                size: 22,
                                color: d == current
                                    ? context.colors.ember
                                    : context.colors.inkFaint,
                              ),
                              if (d == CompactDestination.orders && unpaid > 0)
                                PositionedDirectional(
                                  top: -6,
                                  start: 14,
                                  child: _Badge(unpaid),
                                ),
                            ],
                          ),
                          SizedBox(height: context.space.micro),
                          MawzoonText(
                            d.label.resolve(language),
                            style: context.type.caption,
                            color: d == current
                                ? context.colors.ember
                                : context.colors.inkFaint,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

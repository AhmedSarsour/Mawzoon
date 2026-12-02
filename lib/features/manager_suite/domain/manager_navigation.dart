import '../../../core/localization/localized_text.dart';

// Which back-office pages an account sees, and how they group. Pure: the
// shell asks these, tests pin them. Hiding a page is a courtesy; the server
// refuses a non-manager's every office read and write regardless.

/// The pages of the back office.
enum ManagerTab {
  /// The day's money and the leak. Managers only; their first page.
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

  /// The page's name.
  final LocalizedText label;

  /// Whether only a manager sees it.
  bool get managerOnly => switch (this) {
        ManagerTab.inventory || ManagerTab.recipes => false,
        _ => true,
      };

  /// Its group in the side rail. Null: Activity, which sits alone at the
  /// rail's foot because it is opened rarely.
  ManagerGroup? get group => switch (this) {
        ManagerTab.today ||
        ManagerTab.orders ||
        ManagerTab.customers =>
          ManagerGroup.store,
        ManagerTab.inventory || ManagerTab.recipes => ManagerGroup.kitchen,
        ManagerTab.offers => ManagerGroup.growth,
        ManagerTab.activity => null,
      };
}

/// The side rail's groups: three named chunks instead of seven equal tabs.
enum ManagerGroup {
  /// Money, orders, guests.
  store(label: LocalizedText(ar: 'المتجر', en: 'Store')),

  /// Stock and recipes.
  kitchen(label: LocalizedText(ar: 'المطبخ', en: 'Kitchen')),

  /// Deals that bring guests back.
  growth(label: LocalizedText(ar: 'النمو', en: 'Growth'));

  const ManagerGroup({required this.label});

  /// The group's name.
  final LocalizedText label;
}

/// The parts of the Offers page, listed under it in the rail.
enum OffersSection {
  /// Codes a guest types.
  coupons(label: LocalizedText(ar: 'الكوبونات', en: 'Coupons')),

  /// Meal plans and packs.
  plans(label: LocalizedText(ar: 'الخطط', en: 'Plans')),

  /// Dishes held back for members first.
  drops(label: LocalizedText(ar: 'أطباق جديدة', en: 'New dishes')),

  /// Plan sales and refunds.
  sales(label: LocalizedText(ar: 'المبيعات والاسترداد', en: 'Sales & refunds')),

  /// Duo / Family prices, welcome gift, stamps.
  settings(label: LocalizedText(ar: 'قيم العروض', en: 'Deal values'));

  const OffersSection({required this.label});

  /// The section's name.
  final LocalizedText label;
}

/// The narrow layout's bottom bar. Orders gets its own slot because it is the
/// page opened mid-shift; Today, Customers and Activity share Store.
enum CompactDestination {
  /// Today, Customers, Activity.
  store(label: LocalizedText(ar: 'المتجر', en: 'Store')),

  /// Orders.
  orders(label: LocalizedText(ar: 'الطلبات', en: 'Orders')),

  /// Inventory, Recipes.
  kitchen(label: LocalizedText(ar: 'المطبخ', en: 'Kitchen')),

  /// Offers.
  growth(label: LocalizedText(ar: 'النمو', en: 'Growth'));

  const CompactDestination({required this.label});

  /// The slot's name.
  final LocalizedText label;

  /// Its pages, in display order.
  List<ManagerTab> get tabs => switch (this) {
        CompactDestination.store => const <ManagerTab>[
            ManagerTab.today,
            ManagerTab.customers,
            ManagerTab.activity,
          ],
        CompactDestination.orders => const <ManagerTab>[ManagerTab.orders],
        CompactDestination.kitchen => const <ManagerTab>[
            ManagerTab.inventory,
            ManagerTab.recipes,
          ],
        CompactDestination.growth => const <ManagerTab>[ManagerTab.offers],
      };

  /// The slot holding [tab].
  static CompactDestination of(ManagerTab tab) =>
      CompactDestination.values.firstWhere(
        (CompactDestination d) => d.tabs.contains(tab),
      );
}

/// Whether [tab] shows for this account. Manager pages need the server to
/// have said "manager" and their gateway to exist.
bool tabVisible(
  ManagerTab tab, {
  required bool isManager,
  required bool hasOffice,
  required bool hasOffers,
}) {
  if (!tab.managerOnly) return true;
  if (!isManager) return false;
  return tab == ManagerTab.offers ? hasOffers : hasOffice;
}

/// Every visible page, in enum order.
List<ManagerTab> visibleTabs({
  required bool isManager,
  required bool hasOffice,
  required bool hasOffers,
}) =>
    <ManagerTab>[
      for (final ManagerTab tab in ManagerTab.values)
        if (tabVisible(
          tab,
          isManager: isManager,
          hasOffice: hasOffice,
          hasOffers: hasOffers,
        ))
          tab,
    ];

/// The page to show: the one picked, else the one asked for, else Today for
/// a manager, else Inventory. A pick that stops being visible falls through.
ManagerTab resolveTab({
  required List<ManagerTab> visible,
  ManagerTab? picked,
  ManagerTab? initial,
}) {
  final ManagerTab? want = picked ?? initial;
  if (want != null && visible.contains(want)) return want;
  return visible.contains(ManagerTab.today)
      ? ManagerTab.today
      : ManagerTab.inventory;
}

/// The Offers parts shown: Deal values only with a settings editor.
List<OffersSection> visibleOffersSections({required bool hasSettings}) =>
    <OffersSection>[
      for (final OffersSection s in OffersSection.values)
        if (s != OffersSection.settings || hasSettings) s,
    ];

/// The rail's groups that have at least one visible page, in order.
List<ManagerGroup> visibleGroups(List<ManagerTab> visible) => <ManagerGroup>[
      for (final ManagerGroup g in ManagerGroup.values)
        if (visible.any((ManagerTab t) => t.group == g)) g,
    ];

/// The bottom bar's slots that have at least one visible page, in order.
List<CompactDestination> visibleDestinations(List<ManagerTab> visible) =>
    <CompactDestination>[
      for (final CompactDestination d in CompactDestination.values)
        if (d.tabs.any(visible.contains)) d,
    ];

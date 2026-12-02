import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/features/manager_suite/domain/manager_navigation.dart';

void main() {
  List<ManagerTab> vis({
    bool manager = true,
    bool office = true,
    bool offers = true,
  }) =>
      visibleTabs(isManager: manager, hasOffice: office, hasOffers: offers);

  group('visibleTabs', () {
    test('a non-manager sees only the kitchen, gateways or not', () {
      expect(vis(manager: false), <ManagerTab>[
        ManagerTab.inventory,
        ManagerTab.recipes,
      ]);
    });

    test('a manager without gateways sees only the kitchen', () {
      expect(vis(office: false, offers: false), <ManagerTab>[
        ManagerTab.inventory,
        ManagerTab.recipes,
      ]);
    });

    test('office pages need the office; offers needs offers', () {
      expect(vis(offers: false), isNot(contains(ManagerTab.offers)));
      expect(vis(offers: false), contains(ManagerTab.activity));
      expect(vis(office: false), <ManagerTab>[
        ManagerTab.inventory,
        ManagerTab.recipes,
        ManagerTab.offers,
      ]);
    });

    test('a full manager sees all seven', () {
      expect(vis(), ManagerTab.values);
    });
  });

  group('resolveTab', () {
    test('defaults: Today for a manager, else Inventory', () {
      expect(resolveTab(visible: vis()), ManagerTab.today);
      expect(resolveTab(visible: vis(manager: false)), ManagerTab.inventory);
    });

    test('a pick beats the initial page', () {
      expect(
        resolveTab(
          visible: vis(),
          picked: ManagerTab.orders,
          initial: ManagerTab.recipes,
        ),
        ManagerTab.orders,
      );
    });

    test('a page that is not visible falls through to the default', () {
      expect(
        resolveTab(visible: vis(manager: false), initial: ManagerTab.offers),
        ManagerTab.inventory,
      );
    });
  });

  test('Deal values only with a settings editor', () {
    expect(visibleOffersSections(hasSettings: true), OffersSection.values);
    expect(
      visibleOffersSections(hasSettings: false),
      isNot(contains(OffersSection.settings)),
    );
    expect(visibleOffersSections(hasSettings: false), hasLength(4));
  });

  group('groups', () {
    test('Activity belongs to no group (it sits at the rail foot)', () {
      expect(ManagerTab.activity.group, isNull);
      for (final ManagerTab t in ManagerTab.values) {
        if (t != ManagerTab.activity) expect(t.group, isNotNull, reason: '$t');
      }
    });

    test('only groups with a visible page show', () {
      expect(visibleGroups(vis(manager: false)), <ManagerGroup>[
        ManagerGroup.kitchen,
      ]);
      expect(visibleGroups(vis()), ManagerGroup.values);
      expect(visibleGroups(vis(office: false)), <ManagerGroup>[
        ManagerGroup.kitchen,
        ManagerGroup.growth,
      ]);
    });
  });

  group('bottom bar', () {
    test('every page sits in exactly one slot', () {
      for (final ManagerTab t in ManagerTab.values) {
        final int slots = CompactDestination.values
            .where((CompactDestination d) => d.tabs.contains(t))
            .length;
        expect(slots, 1, reason: '$t');
        expect(CompactDestination.of(t).tabs, contains(t));
      }
    });

    test('only slots with a visible page show', () {
      expect(visibleDestinations(vis(manager: false)), <CompactDestination>[
        CompactDestination.kitchen,
      ]);
      expect(visibleDestinations(vis()), CompactDestination.values);
    });
  });
}

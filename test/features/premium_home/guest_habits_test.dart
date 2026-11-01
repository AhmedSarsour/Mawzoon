import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/arabic_count.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/features/curated_menu/data/signature_plate_catalog.dart';
import 'package:mawzoon/features/curated_menu/domain/signature_plate.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/features/premium_home/domain/guest_habits.dart';
import 'package:mawzoon/services/shared_preferences_habit_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const List<SignaturePlate> _plates = SignaturePlateCatalog.all;
final SignaturePlate _house = _plates.first;
final DateTime _now = DateTime(2026, 10, 27, 13);

MenuAvailability _soldOut(Set<String> ids) =>
    MenuAvailability(<String, StockStatus>{
      for (final String id in ids)
        id: const SoldOut(
          reason: SoldOutReason.belowSafetyBuffer,
          portionsRemaining: 0,
        ),
    });

PlateSelection _kofta(PortionScale s) => PlateSelection(
      protein: MawzoonCatalog.koftaSpicedMince,
      carb: MawzoonCatalog.wholeWheatPasta,
      fiber: MawzoonCatalog.mediterraneanSumacSalad,
      scale: s,
    );

void main() {
  group('heroFor — home never opens empty', () {
    test('a new guest gets the house plate at their portion', () {
      final HeroChoice hero = heroFor(
        habits: GuestHabits.fresh.welcome(PortionScale.athleticLoad),
        availability: MenuAvailability.everything,
        plates: _plates,
      )!;
      expect(hero.signature, _house);
      expect(hero.selection.scale, PortionScale.athleticLoad);
      expect(hero.usual, isFalse);
    });

    test('a returning guest gets their last plate, marked usual', () {
      final GuestHabits h = GuestHabits.fresh
          .recordOrder(_kofta(PortionScale.athleticLoad), _now);
      final HeroChoice hero = heroFor(
        habits: h,
        availability: MenuAvailability.everything,
        plates: _plates,
      )!;
      expect(hero.usual, isTrue);
      expect(hero.selection, _kofta(PortionScale.athleticLoad));
    });

    test('last plate sold out → the first orderable chef plate', () {
      final GuestHabits h = GuestHabits.fresh
          .recordOrder(_kofta(PortionScale.standardBalance), _now);
      final HeroChoice hero = heroFor(
        habits: h,
        availability: _soldOut(<String>{MawzoonCatalog.koftaSpicedMince.id}),
        plates: _plates,
      )!;
      expect(hero.usual, isFalse);
      expect(hero.signature, _house);
    });

    test('house plate sold out → the next chef plate', () {
      final HeroChoice hero = heroFor(
        habits: GuestHabits.fresh,
        availability: _soldOut(<String>{_house.protein.id}),
        plates: _plates,
      )!;
      expect(hero.signature, isNot(_house));
      expect(
        isOrderable(hero.selection, _soldOut(<String>{_house.protein.id})),
        isTrue,
      );
    });

    test('nothing orderable → null (no dead order button)', () {
      final HeroChoice? hero = heroFor(
        habits: GuestHabits.fresh,
        availability: _soldOut(<String>{
          for (final p in MawzoonCatalog.proteins) p.id,
        }),
        plates: _plates,
      );
      expect(hero, isNull);
    });

    test('a past plate whose component left the menu is skipped, not a crash',
        () {
      final GuestHabits h = GuestHabits.decode(
        '{"v":1,"welcomed":true,"portion":"standardBalance","recent":'
        '[{"p":"protein.gone","c":"x","f":"y","s":"standardBalance",'
        '"at":"2026-10-01T10:00:00Z"}]}',
      );
      final HeroChoice hero = heroFor(
        habits: h,
        availability: MenuAvailability.everything,
        plates: _plates,
      )!;
      expect(hero.usual, isFalse);
      expect(hero.signature, _house);
    });
  });

  group('habits', () {
    test('round-trips through storage text', () {
      final GuestHabits h = GuestHabits.fresh
          .welcome(PortionScale.athleticLoad)
          .recordOrder(_kofta(PortionScale.athleticLoad), _now);
      final GuestHabits back = GuestHabits.decode(h.encode());
      expect(back.welcomed, isTrue);
      expect(back.portion, PortionScale.athleticLoad);
      expect(back.recent.single.selection, _kofta(PortionScale.athleticLoad));
    });

    test('garbage reads as a fresh guest', () {
      expect(GuestHabits.decode('not json').welcomed, isFalse);
      expect(GuestHabits.decode('[1,2]').recent, isEmpty);
    });

    test('keeps only the newest plates', () {
      GuestHabits h = GuestHabits.fresh;
      for (int i = 0; i < GuestHabits.keep + 5; i++) {
        h = h.recordOrder(_kofta(PortionScale.standardBalance), _now);
      }
      expect(h.recent, hasLength(GuestHabits.keep));
    });

    test('counts this calendar month only, any portion', () {
      GuestHabits h = GuestHabits.fresh
          .recordOrder(
            _kofta(PortionScale.standardBalance),
            DateTime(2026, 9, 30),
          )
          .recordOrder(_kofta(PortionScale.athleticLoad), DateTime(2026, 10, 2))
          .recordOrder(
            _kofta(PortionScale.standardBalance),
            DateTime(2026, 10, 20),
          );
      h = h.recordOrder(_house.selectionAt(PortionScale.standardBalance), _now);
      expect(h.timesThisMonth(_kofta(PortionScale.standardBalance), _now), 2);
    });

    test('an incomplete plate is not recorded', () {
      expect(
        GuestHabits.fresh.recordOrder(const PlateSelection(), _now).recent,
        isEmpty,
      );
    });

    test('the shared-preferences store round-trips and survives garbage',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesHabitStore.key: '{{{',
      });
      final SharedPreferencesHabitStore store = SharedPreferencesHabitStore();
      expect((await store.load()).welcomed, isFalse);
      await store.save(GuestHabits.fresh.welcome(PortionScale.athleticLoad));
      expect((await store.load()).portion, PortionScale.athleticLoad);
    });
  });

  test('arabicTimes agrees with its count', () {
    expect(arabicTimes(1), 'مرة واحدة');
    expect(arabicTimes(2), 'مرتين');
    expect(arabicTimes(4), '4 مرات');
    expect(arabicTimes(11), '11 مرة');
  });

  test('greeting turns at noon', () {
    expect(greetingAt(DateTime(2026, 1, 1, 9)).ar, 'صباح الخير');
    expect(greetingAt(DateTime(2026, 1, 1, 13)).ar, 'مساء الخير');
    expect(greetingAt(DateTime(2026, 1, 1, 2)).ar, 'مساء الخير');
  });
}

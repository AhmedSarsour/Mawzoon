/// Arabic counted-noun agreement.
///
/// Arabic numeral agreement is not "singular vs plural" — it has four forms,
/// and which one a count takes depends on its last two digits, not its
/// absolute size. Every live, changing count on a screen goes through
/// [arabicCounted] rather than a hand-written string at the call site.
library;

/// [n] agreed with its noun:
/// - `1` → [one] alone (Arabic doesn't say "1 سعرة"), `2` → [two] alone (dual);
/// - last two digits in `3..10` → `$n [few]` (plural);
/// - everything else → `$n [many]` (singular as the counted form), except `0`,
///   which reads as the bare [many].
String arabicCounted(
  int n, {
  required String one,
  required String two,
  required String few,
  required String many,
}) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n == 0) return many;
  final int lastTwoDigits = n % 100;
  return lastTwoDigits >= 3 && lastTwoDigits <= 10 ? '$n $few' : '$n $many';
}

/// The calorie count: `سعرة واحدة`, `سعرتان`, `5 سعرات`, `550 سعرة`.
String arabicKilocalories(int n) => arabicCounted(
      n,
      one: 'سعرة واحدة',
      two: 'سعرتان',
      few: 'سعرات',
      many: 'سعرة',
    );

/// Stock items, in the genitive it takes after a noun (`احفظ جرد …`):
/// `مادة واحدة`, `مادتين`, `8 مواد`, `23 مادة`.
String arabicItemsGenitive(int n) => arabicCounted(
      n,
      one: 'مادة واحدة',
      two: 'مادتين',
      few: 'مواد',
      many: 'مادة',
    );

/// How many times: `مرة واحدة`, `مرتين`, `4 مرات`, `11 مرة`.
String arabicTimes(int n) => arabicCounted(
      n,
      one: 'مرة واحدة',
      two: 'مرتين',
      few: 'مرات',
      many: 'مرة',
    );

/// How many plates: `طبق واحد`, `طبقان`, `3 أطباق`, `11 طبقًا`.
String arabicPlates(int n) => arabicCounted(
      n,
      one: 'طبق واحد',
      two: 'طبقان',
      few: 'أطباق',
      many: 'طبقًا',
    );

/// How many stamps: `ختم واحد`, `ختمان`, `3 أختام`, `11 ختمًا`.
String arabicStamps(int n) => arabicCounted(
      n,
      one: 'ختم واحد',
      two: 'ختمان',
      few: 'أختام',
      many: 'ختمًا',
    );

/// Stamps after a verb or preposition (`يضيف لك …`, `بـ …`): the dual takes
/// its oblique form. `ختم واحد`, `ختمين`, `3 أختام`, `11 ختمًا`.
String arabicStampsOblique(int n) => arabicCounted(
      n,
      one: 'ختم واحد',
      two: 'ختمين',
      few: 'أختام',
      many: 'ختمًا',
    );

/// How many orders: `طلب واحد`, `طلبان`, `3 طلبات`, `11 طلبًا`.
String arabicOrders(int n) => arabicCounted(
      n,
      one: 'طلب واحد',
      two: 'طلبان',
      few: 'طلبات',
      many: 'طلبًا',
    );

/// How many people: `شخص واحد`, `شخصان`, `3 أشخاص`, `11 شخصًا`.
String arabicPeople(int n) => arabicCounted(
      n,
      one: 'شخص واحد',
      two: 'شخصان',
      few: 'أشخاص',
      many: 'شخصًا',
    );

/// How many customers: `زبون واحد`, `زبونان`, `3 زبائن`, `11 زبونًا`.
String arabicCustomers(int n) => arabicCounted(
      n,
      one: 'زبون واحد',
      two: 'زبونان',
      few: 'زبائن',
      many: 'زبونًا',
    );

/// How many tickets: `تذكرة واحدة`, `تذكرتان`, `3 تذاكر`, `11 تذكرة`.
String arabicTickets(int n) => arabicCounted(
      n,
      one: 'تذكرة واحدة',
      two: 'تذكرتان',
      few: 'تذاكر',
      many: 'تذكرة',
    );

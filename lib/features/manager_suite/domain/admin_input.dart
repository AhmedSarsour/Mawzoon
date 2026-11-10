import '../../../core/pricing/money.dart';

// Parsing what a manager types into the offer forms. Whole numbers and money
// in integers only: no double ever touches a price.

/// `10` or `10.5` or `10.50` as agorot. Null for anything else, a negative, or
/// more than two decimals.
Money? parseShekels(String text) {
  final RegExpMatch? m =
      RegExp(r'^(\d{1,6})(?:\.(\d{1,2}))?$').firstMatch(text.trim());
  if (m == null) return null;
  final int whole = int.parse(m.group(1)!);
  final String frac = (m.group(2) ?? '').padRight(2, '0');
  return Money(whole * Money.minorPerMajor + int.parse(frac));
}

/// A whole number from 0 up to [max], or null.
int? parseCount(String text, {int max = 1000000}) {
  final String t = text.trim();
  if (!RegExp(r'^\d{1,7}$').hasMatch(t)) return null;
  final int n = int.parse(t);
  return n > max ? null : n;
}

/// `20` or `12.5` percent as basis points (2000, 1250). Null if not a
/// percentage between 0 and 100 with at most two decimals.
int? parsePercentBasisPoints(String text) {
  final Money? m = parseShekels(text);
  if (m == null || m.minorUnits > 10000) return null;
  return m.minorUnits;
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/config/launch_switches.dart';
import 'package:mawzoon/features/offers/domain/plan_terms.dart';

void main() {
  final Iterable<String> all = PlanTerms.sections.expand(
    (TermsSection s) =>
        <String>[s.heading.ar, s.heading.en, s.body.ar, s.body.en],
  );

  test('the pause length in the terms is the one the server enforces', () {
    final String sql = File(
      'supabase/migrations/20261101130000_module14_offers.sql',
    ).readAsStringSync();
    final String days =
        RegExp(r'v_days constant integer := (\d+);').firstMatch(sql)!.group(1)!;
    final TermsSection pause = PlanTerms.sections.firstWhere(
      (TermsSection s) => s.heading.en == 'Pausing',
    );
    expect(pause.body.ar, contains('$days يومًا'));
    expect(pause.body.en, contains('$days days'));
  });

  test('plans are said not to renew, never the opposite', () {
    final String text = all.join(' ');
    expect(text, contains('لا تتجدد'));
    expect(text, contains('does not renew'));
    expect(text.toLowerCase(), isNot(contains('until you cancel')));
  });

  test('digits are 0-9, never Arabic-Indic', () {
    for (final String s in all) {
      expect(s, isNot(matches(RegExp('[٠-٩]'))), reason: s);
    }
  });
  group('plan sales are blocked until the terms are signed off', () {
    test('GUARD: the switch is never on while the terms are unreviewed', () {
      // Turning LaunchSwitches.planSales on makes this fail until a lawyer's
      // review date and the restaurant's phone are filled in.
      if (LaunchSwitches.planSales) {
        expect(
          PlanTerms.reviewedOn,
          isNotNull,
          reason: 'planSales is on but PlanTerms.reviewedOn is null',
        );
        expect(
          PlanTerms.contactPhone,
          isNotEmpty,
          reason: 'planSales is on but PlanTerms.contactPhone is empty',
        );
      }
    });

    test('the shipped state sells nothing', () {
      expect(LaunchSwitches.planSales, isFalse);
      expect(planSalesOpen(), isFalse);
    });

    test('sales open only when all three are in place', () {
      final DateTime day = DateTime.utc(2026, 12, 1);
      bool open({bool on = true, DateTime? reviewed, String phone = ''}) =>
          planSalesAllowed(
            switchOn: on,
            reviewedOn: reviewed,
            contactPhone: phone,
          );
      expect(open(reviewed: day, phone: '03-555-0100'), isTrue);
      expect(open(on: false, reviewed: day, phone: '03-555-0100'), isFalse);
      expect(open(phone: '03-555-0100'), isFalse, reason: 'not reviewed');
      expect(open(reviewed: day), isFalse, reason: 'nobody to call');
    });
  });

}

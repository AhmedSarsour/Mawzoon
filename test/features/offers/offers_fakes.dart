import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/offers/application/offers_controller.dart';
import 'package:mawzoon/features/offers/domain/offer_rules.dart';
import 'package:mawzoon/features/offers/domain/offers.dart';
import 'package:mawzoon/features/offers/presentation/offers_scope.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

const BundledMawzoonFonts fonts = BundledMawzoonFonts();

/// The server's seeded plans (placeholder prices).
const List<OfferPlan> seededPlans = <OfferPlan>[
  OfferPlan(
    code: 'plates_12',
    nameAr: '12 طبقًا في الشهر',
    nameEn: '12 plates a month',
    price: Money(51600),
    plates: 12,
    memberBasisPoints: 0,
    earlyAccessHours: 48,
    periodDays: 30,
    rolloverCap: 4,
    isPack: false,
  ),
  OfferPlan(
    code: 'plates_20',
    nameAr: '20 طبقًا في الشهر',
    nameEn: '20 plates a month',
    price: Money(78000),
    plates: 20,
    memberBasisPoints: 0,
    earlyAccessHours: 72,
    periodDays: 30,
    rolloverCap: 4,
    isPack: false,
  ),
  OfferPlan(
    code: 'card',
    nameAr: 'بطاقة موزون',
    nameEn: 'Mawzoon Card',
    price: Money(2900),
    plates: 0,
    memberBasisPoints: 1000,
    earlyAccessHours: 24,
    periodDays: 30,
    rolloverCap: 0,
    isPack: false,
  ),
  OfferPlan(
    code: 'week_pack',
    nameAr: 'غداء الأسبوع',
    nameEn: 'Week pack',
    price: Money(21900),
    plates: 5,
    memberBasisPoints: 0,
    earlyAccessHours: 0,
    periodDays: 30,
    rolloverCap: 0,
    isPack: true,
  ),
];

final DateTime serverNow = DateTime.utc(2026, 11, 1, 12);

/// A snapshot with sensible defaults; override what a test cares about.
OffersSnapshot snapshot({
  bool phoneVerified = true,
  int credits = 0,
  int memberBasisPoints = 0,
  int earlyAccessHours = 0,
  Money saved = Money.zero,
  OfferMembership? membership,
  List<OfferPlan> plans = seededPlans,
  List<DishDrop> drops = const <DishDrop>[],
  BundlePrices? bundles,
  List<OfferReward> rewards = const <OfferReward>[],
  OfferPrograms? programs,
  LoyaltyCard? loyalty,
  DateTime? now,
}) =>
    OffersSnapshot(
      serverNow: now ?? serverNow,
      phoneVerified: phoneVerified,
      credits: credits,
      memberBasisPoints: memberBasisPoints,
      earlyAccessHours: earlyAccessHours,
      saved: saved,
      membership: membership,
      plans: plans,
      drops: drops,
      bundles: bundles,
      rewards: rewards,
      programs: programs,
      loyalty: loyalty,
    );

/// An [OffersGateway] with scripted answers and a call log.
final class FakeOffers implements OffersGateway {
  FakeOffers({this.snap, this.coupon});

  OffersSnapshot? snap;
  CouponCheck? coupon;
  Referral? referralAnswer;
  MemberPerks? perks;
  int claims = 0;
  bool pauseOk = true;
  bool resumeOk = true;
  int loads = 0;
  final List<String> checked = <String>[];
  final List<String> calls = <String>[];

  /// Runs once per load; lets a test change the answer over time.
  void Function()? onLoad;

  @override
  Future<OffersSnapshot?> load() async {
    loads++;
    onLoad?.call();
    return snap;
  }

  @override
  Future<CouponCheck?> checkCoupon(String code) async {
    checked.add(code);
    return coupon;
  }

  @override
  Future<bool> pause() async {
    calls.add('pause');
    return pauseOk;
  }

  @override
  Future<bool> resume() async {
    calls.add('resume');
    return resumeOk;
  }

  @override
  Future<Referral?> referral() async {
    calls.add('referral');
    return referralAnswer;
  }

  @override
  Future<MemberPerks?> claimPerks() async {
    claims++;
    onClaim?.call();
    return perks;
  }

  /// Runs once per claim; lets a test change what the next load says.
  void Function()? onClaim;
}

/// A [PhoneVerifier] with scripted answers.
final class FakeVerifier implements PhoneVerifier {
  PhoneCodeRequest request = PhoneCodeRequest.sent;
  PhoneCodeResult result = PhoneCodeResult.verified;
  final List<String> requested = <String>[];
  final List<String> submitted = <String>[];

  @override
  Future<PhoneCodeRequest> requestCode(String e164) async {
    requested.add(e164);
    return request;
  }

  @override
  Future<PhoneCodeResult> submitCode(String code) async {
    submitted.add(code);
    return result;
  }
}

/// A controller whose server clock only moves when the test says so.
OffersController controllerFor(
  FakeOffers gateway, {
  Duration Function()? elapsed,
}) =>
    OffersController(
      gateway: gateway,
      clock: (DateTime now) => ServerClock(now, elapsed: elapsed),
    );

/// Wraps [home] in the app theme, Arabic, and an [OffersScope].
Widget offersApp({
  required Widget home,
  OffersController? controller,
  PhoneVerifier? verifier,
  String? Function()? verifiedPhone,
  ThemeMode mode = ThemeMode.dark,
  bool reducedMotion = false,
  bool planSales = true,
  ValueNotifier<bool>? online,
  Widget Function(Widget app)? wrap,
}) =>
    MaterialApp(
      theme: AppTheme.light(fonts: fonts),
      darkTheme: AppTheme.dark(fonts: fonts),
      themeMode: mode,
      locale: const Locale('ar'),
      supportedLocales: mawzoonSupportedLocales,
      localizationsDelegates: mawzoonLocalizationsDelegates,
      builder: (BuildContext context, Widget? app) {
        Widget child = wrap == null ? app! : wrap(app!);
        if (controller != null) {
          child = OffersScope(
            controller: controller,
            verifier: verifier,
            verifiedPhone: verifiedPhone,
            planSales: planSales,
            online: online,
            child: child,
          );
        }
        return reducedMotion
            ? MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child,
              )
            : child;
      },
      home: home,
    );

/// Phone-sized surface for the test.
Future<void> phoneSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

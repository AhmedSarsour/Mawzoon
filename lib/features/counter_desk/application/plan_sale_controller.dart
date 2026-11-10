import 'package:flutter/foundation.dart';

import '../../../services/idempotency_key.dart';
import '../../cart_checkout/domain/guest_phone.dart';
import '../../offers/domain/offers.dart';
import '../domain/plan_desk.dart';

/// Where the sale form has got to.
enum PlanSalePhase {
  /// Typing a number and picking a plan.
  editing,

  /// "Did you take the money?" — one extra tap beats selling the wrong plan.
  confirming,

  /// Waiting for the server.
  selling,
}

/// The cashier's sell-a-plan form.
///
/// ## The key rule
///
/// One idempotency key per sale. It is kept while the outcome is unknown, so
/// a retry after a lost answer can't sell twice. It is replaced the moment the
/// phone or the plan changes, because the server answers a repeated key with
/// the *first* sale: reusing it for a different guest would silently sell
/// nothing and report success.
class PlanSaleController extends ChangeNotifier {
  /// Creates the controller.
  PlanSaleController({
    required PlanDesk desk,
    required Future<List<OfferPlan>?> Function() loadPlans,
    String Function()? newKey,
  })  : _desk = desk,
        _loadPlans = loadPlans,
        _newKey = newKey ?? newIdempotencyKey {
    _key = _newKey();
  }

  final PlanDesk _desk;
  final Future<List<OfferPlan>?> Function() _loadPlans;
  final String Function() _newKey;

  late String _key;
  List<OfferPlan>? _plans;
  bool _plansFailed = false;
  String _phoneText = '';
  String? _planCode;
  PlanSalePhase _phase = PlanSalePhase.editing;
  PlanSaleResult? _result;
  OfferPlan? _lastSold;
  String? _lastSoldPhone;

  /// Plans on sale, or null until loaded.
  List<OfferPlan>? get plans => _plans;

  /// The plan list couldn't be loaded.
  bool get plansFailed => _plansFailed;

  /// The number as typed.
  String get phoneText => _phoneText;

  /// The number as a normalised `+972…`, or null if it isn't a mobile yet.
  String? get phone => israeliMobile(_phoneText);

  /// The chosen plan, or null.
  OfferPlan? get selected {
    final String? code = _planCode;
    if (code == null) return null;
    for (final OfferPlan p in _plans ?? const <OfferPlan>[]) {
      if (p.code == code) return p;
    }
    return null;
  }

  /// Where the form is.
  PlanSalePhase get phase => _phase;

  /// How the last attempt ended, or null.
  PlanSaleResult? get result => _result;

  /// The plan just sold, for the confirmation line.
  OfferPlan? get lastSold => _lastSold;

  /// The number it was sold to (`+972…`).
  String? get lastSoldPhone => _lastSoldPhone;

  /// The key the next attempt will send. Exposed for tests.
  @visibleForTesting
  String get key => _key;

  /// Whether "ask" may be tapped.
  bool get canAsk =>
      _phase == PlanSalePhase.editing && phone != null && selected != null;

  /// Loads the plans.
  Future<void> start() async {
    final List<OfferPlan>? plans = await _loadPlans();
    _plans = plans;
    _plansFailed = plans == null;
    notifyListeners();
  }

  /// The cashier typed.
  void setPhone(String text) {
    if (text == _phoneText) return;
    _phoneText = text;
    _fresh();
  }

  /// The cashier picked a plan.
  void selectPlan(String code) {
    if (code == _planCode) return;
    _planCode = code;
    _fresh();
  }

  void _fresh() {
    _key = _newKey();
    _result = null;
    _phase = PlanSalePhase.editing;
    notifyListeners();
  }

  /// First tap: ask whether the money was taken.
  void ask() {
    if (!canAsk) return;
    _result = null;
    _phase = PlanSalePhase.confirming;
    notifyListeners();
  }

  /// Back out of the question.
  void back() {
    if (_phase != PlanSalePhase.confirming) return;
    _phase = PlanSalePhase.editing;
    notifyListeners();
  }

  /// "Yes, I took the money": record the sale.
  Future<void> confirm() async {
    final String? number = phone;
    final OfferPlan? plan = selected;
    if (_phase != PlanSalePhase.confirming || number == null || plan == null) {
      return;
    }
    _phase = PlanSalePhase.selling;
    notifyListeners();
    final PlanSaleResult outcome = await _desk.sell(
      phone: number,
      planCode: plan.code,
      idempotencyKey: _key,
    );
    _result = outcome;
    if (outcome == PlanSaleResult.sold) {
      _lastSold = plan;
      _lastSoldPhone = number;
      // Done: the next sale is a new one, even to the same guest.
      _phoneText = '';
      _planCode = null;
      _key = _newKey();
      _phase = PlanSalePhase.editing;
    } else {
      // Unknown or refused: stay on the question so "yes" retries with the
      // same key.
      _phase = outcome == PlanSaleResult.failed
          ? PlanSalePhase.confirming
          : PlanSalePhase.editing;
    }
    notifyListeners();
  }
}

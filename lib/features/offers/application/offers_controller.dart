import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/offer_rules.dart';
import '../domain/offers.dart';

/// Holds what the server last said about this guest's offers.
///
/// Offers never block ordering: while the gateway can't answer, [snapshot] is
/// null and every offer surface hides itself. A failed reload keeps the last
/// good snapshot rather than flashing the offers away.
class OffersController extends ChangeNotifier {
  /// Creates the controller. [clock] builds the server clock for a snapshot
  /// (injectable for tests).
  OffersController({
    required OffersGateway gateway,
    ServerClock Function(DateTime serverNow)? clock,
  })  : _gateway = gateway,
        _makeClock = clock ?? ServerClock.new;

  final OffersGateway _gateway;
  final ServerClock Function(DateTime) _makeClock;

  OffersSnapshot? _snapshot;
  ServerClock? _clock;
  Timer? _boundary;
  bool _loading = false;
  bool _disposed = false;

  /// The latest answer, or null before the first one (or if none came).
  OffersSnapshot? get snapshot => _snapshot;

  /// A reload is in flight.
  bool get loading => _loading;

  /// The server's time now, or null before the first answer.
  DateTime? get serverNow => _clock?.now();

  /// Dishes closed to this guest right now.
  Set<String> get lockedItems {
    final OffersSnapshot? s = _snapshot;
    final DateTime? now = serverNow;
    if (s == null || now == null) return const <String>{};
    return lockedItemIds(
      s.drops,
      earlyAccessHours: s.earlyAccessHours,
      now: now,
    );
  }

  /// Dishes open to a member before everyone else.
  List<DishDrop> get earlyAccess {
    final OffersSnapshot? s = _snapshot;
    final DateTime? now = serverNow;
    if (s == null || now == null) return const <DishDrop>[];
    return earlyAccessNow(
      s.drops,
      earlyAccessHours: s.earlyAccessHours,
      now: now,
    );
  }

  /// Whether the plan is paused right now, by the server's clock.
  bool get paused {
    final OfferMembership? m = _snapshot?.membership;
    final DateTime? now = serverNow;
    return m != null && now != null && m.isPausedAt(now);
  }

  /// Asks the server. Safe to call often; overlapping calls collapse.
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    final OffersSnapshot? next = await _gateway.load();
    _loading = false;
    if (_disposed) return;
    // A closed or missing code may open after an order is collected: ask again.
    if (_referral is! ReferralOpen) _askedReferral = false;
    if (next != null) {
      _snapshot = next;
      _clock = _makeClock(next.serverNow);
      _scheduleBoundary();
    }
    notifyListeners();
  }

  Referral? _referral;
  bool _askedReferral = false;

  /// The invitation answer once asked, or null before (or if unreachable).
  Referral? get referral => _referral;

  /// Asks for the invitation code once per app run, or again after a failed or
  /// closed answer on the next [load]. Asking makes the code, so only guests
  /// with a proven phone ask.
  Future<void> ensureReferral() async {
    if (_askedReferral || _snapshot?.phoneVerified != true) return;
    _askedReferral = true;
    final Referral? answer = await _gateway.referral();
    if (_disposed) return;
    _referral = answer;
    notifyListeners();
  }

  /// Whether [code] works. Null when the server can't be reached.
  Future<CouponCheck?> checkCoupon(String code) => _gateway.checkCoupon(code);

  /// Pauses the plan, then refreshes. False when refused or unreachable.
  Future<bool> pause() async {
    final bool ok = await _gateway.pause();
    if (ok) await load();
    return ok;
  }

  /// Resumes the plan, then refreshes. False when refused or unreachable.
  Future<bool> resume() async {
    final bool ok = await _gateway.resume();
    if (ok) await load();
    return ok;
  }

  /// Sleeps until the next dish unlocks or goes public, then tells listeners.
  void _scheduleBoundary() {
    _boundary?.cancel();
    final OffersSnapshot? s = _snapshot;
    final DateTime? now = serverNow;
    if (s == null || now == null) return;
    final DateTime? next = nextDropBoundary(
      s.drops,
      earlyAccessHours: s.earlyAccessHours,
      now: now,
    );
    if (next == null) return;
    // A second of slack so the check lands just after the boundary.
    _boundary = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (_disposed) return;
      notifyListeners();
      _scheduleBoundary();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _boundary?.cancel();
    super.dispose();
  }
}

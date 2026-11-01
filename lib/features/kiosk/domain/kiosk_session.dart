/// One customer's identity on a shared tablet.
///
/// The server allows one unpaid order per guest, and a tablet is one guest
/// unless each customer gets their own: without this the second customer would
/// be refused because of the first one's unpaid order.
abstract interface class KioskSession {
  /// Ends the last customer's session and starts a fresh one. Never throws; if
  /// it fails the next order retries, it doesn't crash the kiosk.
  Future<void> reset();
}

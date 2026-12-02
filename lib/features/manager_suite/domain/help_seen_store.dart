import 'office_help.dart';

/// Remembers which pages' "?" has already been seen, so it pulses only on a
/// page's first visit. Failures read as "seen": a quiet "?" is the safe side.
abstract interface class HelpSeenStore {
  /// Whether [page]'s help has been seen (or the store can't tell).
  Future<bool> seen(OfficeHelpPage page);

  /// Marks [page]'s help seen. Best effort.
  Future<void> markSeen(OfficeHelpPage page);
}

/// In memory, for tests and demos.
final class MemoryHelpSeenStore implements HelpSeenStore {
  /// Creates the store, optionally with [initial] pages already seen.
  MemoryHelpSeenStore([Set<OfficeHelpPage>? initial])
      : _seen = <OfficeHelpPage>{...?initial};

  final Set<OfficeHelpPage> _seen;

  @override
  Future<bool> seen(OfficeHelpPage page) async => _seen.contains(page);

  @override
  Future<void> markSeen(OfficeHelpPage page) async => _seen.add(page);
}

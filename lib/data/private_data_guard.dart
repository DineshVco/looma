/// Web only: a phone's browser may be shared, so signing out removes her
/// private data (mood log, journal, safety plan, saved guides and the PIN
/// vault) from this browser.
///
/// It listens to the signed-in account: when nobody is signed in, or a
/// different account signs in, the data is wiped. That covers every way of
/// signing out (the Me button, "Forgot PIN", leaving during sign-up, an
/// expired session).
class PrivateDataGuard {
  PrivateDataGuard({required this.wipe});

  final Future<void> Function() wipe;

  String? _uid;
  bool _started = false;

  /// The signed-in account changed ([uid] null: nobody).
  Future<void> onUser(String? uid) async {
    final before = _uid;
    final first = !_started;
    _started = true;
    _uid = uid;
    // Nobody signed in (also at start: her session ended while away), or
    // another account took over this browser.
    if (uid == null || (!first && before != null && before != uid)) {
      try {
        await wipe();
      } catch (_) {
        // Best effort: the keys are sealed with her PIN anyway.
      }
    }
  }
}

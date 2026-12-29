import 'dart:async';

typedef PostSendHousekeepingCallback = void Function({
  required bool includeRead,
  required bool includeReactions,
});

/// Debounces post-send reads while retaining every requested housekeeping task.
class PostSendHousekeeping {
  PostSendHousekeeping({
    required this.onFlush,
    this.delay = const Duration(milliseconds: 800),
  });

  final PostSendHousekeepingCallback onFlush;
  final Duration delay;
  Timer? _timer;
  bool _includeRead = false;
  bool _includeReactions = false;
  bool _disposed = false;

  void schedule({bool includeRead = true, bool includeReactions = true}) {
    if (_disposed) return;
    _includeRead = _includeRead || includeRead;
    _includeReactions = _includeReactions || includeReactions;
    _timer?.cancel();
    _timer = Timer(delay, _flush);
  }

  void _flush() {
    _timer = null;
    final bool includeRead = _includeRead;
    final bool includeReactions = _includeReactions;
    _includeRead = false;
    _includeReactions = false;
    onFlush(includeRead: includeRead, includeReactions: includeReactions);
  }

  void dispose({bool flushRead = false}) {
    final bool readPending = flushRead && _includeRead;
    _timer?.cancel();
    _timer = null;
    _includeRead = false;
    _includeReactions = false;
    _disposed = true;
    if (readPending) {
      onFlush(includeRead: true, includeReactions: false);
    }
  }
}

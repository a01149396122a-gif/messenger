import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/post_send_housekeeping.dart';

void main() {
  test('post-send work coalesces at 800ms and keeps the union of requests', () {
    final List<(bool, bool)> calls = <(bool, bool)>[];

    fakeAsync((FakeAsync clock) {
      final work = PostSendHousekeeping(
        onFlush: ({required bool includeRead, required bool includeReactions}) {
          calls.add((includeRead, includeReactions));
        },
      );

      work.schedule(includeRead: true, includeReactions: false);
      clock.elapse(const Duration(milliseconds: 500));
      work.schedule(includeRead: false, includeReactions: true);
      clock.elapse(const Duration(milliseconds: 799));
      expect(calls, isEmpty);

      clock.elapse(const Duration(milliseconds: 1));
      expect(calls, <(bool, bool)>[(true, true)]);

      work.schedule(includeRead: false, includeReactions: false);
      clock.elapse(const Duration(milliseconds: 799));
      expect(calls, hasLength(1));
      clock.elapse(const Duration(milliseconds: 1));
      expect(calls, <(bool, bool)>[(true, true), (false, false)]);
      work.dispose();
    });
  });

  test('dispose flushes pending read without running reactions', () {
    final List<(bool, bool)> calls = <(bool, bool)>[];

    fakeAsync((FakeAsync clock) {
      final work = PostSendHousekeeping(
        onFlush: ({required bool includeRead, required bool includeReactions}) {
          calls.add((includeRead, includeReactions));
        },
      );
      work.schedule(includeRead: true, includeReactions: true);
      work.dispose(flushRead: true);
      expect(calls, <(bool, bool)>[(true, false)]);
      clock.elapse(const Duration(seconds: 1));
      expect(calls, <(bool, bool)>[(true, false)]);
    });
  });

  test('dispose cancels pending work unless a read flush is requested', () {
    final List<(bool, bool)> calls = <(bool, bool)>[];

    fakeAsync((FakeAsync clock) {
      final work = PostSendHousekeeping(
        onFlush: ({required bool includeRead, required bool includeReactions}) {
          calls.add((includeRead, includeReactions));
        },
      );
      work.schedule();
      work.dispose();
      clock.elapse(const Duration(seconds: 1));
      expect(calls, isEmpty);
    });
  });
}

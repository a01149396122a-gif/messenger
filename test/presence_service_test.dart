import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/presence_service.dart';

void main() {
  test('الفترة أقل من نافذة السيرفر (30 ثانية) — وإلا الإشعار بيتكرر', () {
    expect(PresenceService().interval.inSeconds, lessThan(30));
  });

  test('بتبعت نبضة فورًا وبعدين كل فترة، وبتقف لما stop', () {
    fakeAsync((async) {
      var pings = 0;
      final service = PresenceService(interval: const Duration(seconds: 20));
      service.start(() async => pings++);
      async.flushMicrotasks();

      expect(pings, 1, reason: 'أول نبضة فورًا عند تسجيل الدخول');

      async.elapse(const Duration(seconds: 20));
      expect(pings, 2);

      async.elapse(const Duration(seconds: 40));
      expect(pings, 4);

      service.stop();
      async.elapse(const Duration(minutes: 2));
      expect(pings, 4, reason: 'بعد stop مفيش نبضات');
    });
  });

  test('فشل النبضة ما بيوقفش النبضات اللي بعدها', () {
    fakeAsync((async) {
      var attempts = 0;
      final service = PresenceService(interval: const Duration(seconds: 20));
      service.start(() async {
        attempts++;
        throw StateError('مفيش نت');
      });
      async.flushMicrotasks();
      expect(attempts, 1);

      async.elapse(const Duration(seconds: 20));
      expect(attempts, 2, reason: 'النبضة الجاية بتحاول تاني');

      service.stop();
    });
  });

  test('start مرتين ما بيعملش مؤقتين ولا يضاعف المعدل', () {
    fakeAsync((async) {
      var pings = 0;
      final service = PresenceService(interval: const Duration(seconds: 20));
      service.start(() async => pings++);
      service.start(() async => pings++);
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 60));
      // نبضة فورية واحدة + 3 نبضات للفترات. لو كان فيه مؤقتين كانوا بقوا 7.
      expect(pings, 4);

      service.stop();
    });
  });
}

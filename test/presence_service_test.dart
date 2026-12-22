import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/presence_service.dart';

void main() {
  // النبضة مش محتاجة تبقى أسرع من دقيقة.
  //
  // الاختبار ده كان بيحرس نافذة الـ٣٠ ثانية القديمة: دالة الإشعارات كانت
  // بتستبعد أي مستلم `last_seen_at` بتاعه أحدث من ٣٠ ثانية، فنبضة كل ٢٠
  // ثانية كانت شرط عشان مايتكررش الإشعار. الاستبعاد ده اتشال من الدالة
  // نفسها (`supabase/functions/push/index.ts`: «مفيش أي استبعاد بحسب
  // last_seen_at») ومن التريجر (`patch_084_always_push_trigger.sql`)،
  // والسكوت وقت فتح المحادثة بقى على الجهاز. النبضة كل ٢٠ ثانية بقت ١٨٠
  // طلب في الساعة على الفاضي (PR #36)، فالفترة دلوقتي ٥ دقايق.
  test('الفترة مش أسرع من دقيقة — مفيش نافذة ٣٠ ثانية محتاجة حراسة', () {
    expect(
      PresenceService().interval,
      greaterThanOrEqualTo(const Duration(minutes: 1)),
    );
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

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/push_service.dart';

/// الدوس على إشعار بيفتح محادثة واحدة بس، ومرة واحدة.
///
/// المحادثة اللي جاية من إشعار والتطبيق مقفول بتتخزّن لحد ما قايمة المحادثات
/// تفتح وتسأل عنها. المشكلة كانت إن التخزين بيفضل معلّق حتى بعد ما القايمة
/// استهلكت الحدث، فأول ما القايمة تتبني من جديد (خروج ودخول، أو إعادة بناء
/// الشجرة) التطبيق يفتح محادثة قديمة من غير ما المستخدم يدوس حاجة.
void main() {
  test('القايمة مفتوحة: الحدث بيوصلها ومفيش محادثة معلّقة', () async {
    final push = PushService.instance;
    final seen = <String>[];
    final sub = push.chatOpens.listen(seen.add);

    push.openChat('c1');
    await Future<void>.delayed(Duration.zero);

    expect(seen, <String>['c1']);
    expect(push.takePendingChat(), isNull,
        reason: 'المستمع استهلك الحدث — مفيش حاجة تفضل معلّقة');
    await sub.cancel();
  });

  test('التطبيق كان مقفول: المحادثة بتتخزّن لحد ما القايمة تفتح', () async {
    final push = PushService.instance;

    push.openChat('c2');

    expect(push.takePendingChat(), 'c2');
    expect(push.takePendingChat(), isNull, reason: 'بتتسلّم مرة واحدة بس');
  });

  test('معرّف فاضي مايفتحش حاجة', () async {
    final push = PushService.instance;

    push.openChat('');

    expect(push.takePendingChat(), isNull);
  });
}

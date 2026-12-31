// خطة مشاركة المحدد في المعرض: عنصر واحد → المسار القديم، أكتر من واحد →
// `shareMediaMultiple`. العيب اللي التست ده بيحرسه: الشاشة كانت بتاخد أول
// عنصر وتقول للمستخدم إنها بتشارك الأول بس، حتى لما يحدد تلاتة.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/share_plan.dart';

ChatMessage _msg(String id, {String? path}) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: 1,
      senderId: 'u1',
      content: '',
      type: 'image',
      createdAt: DateTime.utc(2026, 12, 31),
      metadata: path == null ? null : <String, dynamic>{'path': path},
    );

void main() {
  test('عنصر واحد: خطة بمسار واحد ومش multiple', () {
    final SharePlan? plan = SharePlan.from(<ChatMessage>[
      _msg('m1', path: 'chat-1/a.jpg'),
    ]);
    expect(plan, isNotNull);
    expect(plan!.isMultiple, isFalse, reason: 'واحد لازم يمشي على المسار القديم');
    expect(plan.paths, <String>['chat-1/a.jpg']);
    expect(plan.names, <String>['a.jpg']);
  });

  test('تلاتة: خطة multiple بكل المسارات بالترتيب', () {
    final SharePlan? plan = SharePlan.from(<ChatMessage>[
      _msg('m1', path: 'chat-1/a.jpg'),
      _msg('m2', path: 'chat-1/b.png'),
      _msg('m3', path: 'chat-1/c.gif'),
    ]);
    expect(plan!.isMultiple, isTrue);
    expect(plan.paths, <String>['chat-1/a.jpg', 'chat-1/b.png', 'chat-1/c.gif']);
    expect(plan.names, <String>['a.jpg', 'b.png', 'c.gif']);
  });

  test('عناصر من غير مرفق بتتخطى، والفاضي كله بيرجع null', () {
    final SharePlan? mixed = SharePlan.from(<ChatMessage>[
      _msg('m1', path: 'chat-1/a.jpg'),
      _msg('m2'),
      _msg('m3', path: 'chat-1/c.gif'),
    ]);
    expect(mixed!.paths.length, 2);
    expect(mixed.isMultiple, isTrue);

    expect(SharePlan.from(<ChatMessage>[_msg('m4')]), isNull);
    expect(SharePlan.from(<ChatMessage>[]), isNull);
  });
}

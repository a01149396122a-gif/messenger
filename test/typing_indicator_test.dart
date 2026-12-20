import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/typing_service.dart';

import 'fake_repository.dart';

/// مؤشر «بيكتب»: إشارة الخروج لازم تتبعت للمحادثة الصح حتى لو الخدمة
/// استخدمت أكتر من مرة (كان فيه سباق بيمسح المحادثة الجديدة).
void main() {
  test('send() بتبعت للمحادثة اللي اتعمل عليها watch', () async {
    final repo = FakeRepository();
    final service = TypingService(repository: repo, myUserId: 'me');

    service.watch('chat-1');
    await service.send();
    expect(repo.calls.contains('sendTypingSignal:chat-1'), isTrue);

    await service.dispose();
  });

  test('watch تاني مش بيمسح المحادثة الجديدة (سباق dispose)', () async {
    final repo = FakeRepository();
    final service = TypingService(repository: repo, myUserId: 'me');

    service.watch('chat-1');
    // watch تانية قبل ما الأولى تخلص: القديمة بتتلغي من غير ما تصفّر
    // المحادثة الجديدة.
    service.watch('chat-2');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await service.send();

    expect(repo.calls.contains('sendTypingSignal:chat-2'), isTrue);
    expect(repo.calls.contains('sendTypingSignal:chat-1'), isFalse);

    await service.dispose();
  });
}

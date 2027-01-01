// حارس التزاحم على فحص رأس المحادثة (`_pollHead`).
//
// العيب اللي كان: كل إشارة (realtime، إعادة اتصال، رجوع التطبيق، مؤقت
// الصحة) كانت بتفتح فحص جديد حتى لو واحد شغال، فالإرسال الواحد كان
// بيطلّع ٢–٣ طلبات `messages` GET. الحارس بيأجّل الإشارة لآخر الفحص
// بدل ما يفتح واحد تاني — مش بيلغيها.
//
// بيتشغل بـ: flutter test test/chat_poll_head_guard_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بيسجّل كل فحص رأس، وبيسمح للاختبار يمسك الفحص مفتوح.
class _GatedRepository extends FakeRepository {
  _GatedRepository({super.chats, super.messages});

  Completer<void>? gate;
  int probes = 0;

  @override
  Future<List<ChatMessage>> loadNewer({
    required String chatId,
    required int afterSeq,
    int limit = 50,
  }) async {
    probes++;
    final held = gate;
    if (held != null) await held.future;
    return super.loadNewer(chatId: chatId, afterSeq: afterSeq, limit: limit);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('إشارات متتالية وفحص شغال = فحص واحد + إعادة واحدة',
      (tester) async {
    final repo = _GatedRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // فحص أول شغال ومتمسك.
    repo.gate = Completer<void>();
    await tester.pump(const Duration(seconds: 30));
    expect(repo.probes, 1, reason: 'المؤقت فتح فحص');

    // إشارتين جايين والفحص لسه شغال: مفيش فحص جديد.
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    expect(repo.probes, 1,
        reason: 'الإشارة والفحص شغال بتتأجل، مش بتفتح طلب تاني');

    // الفحص خلص: الإشارة المؤجلة بتنفّذ مرة واحدة بس.
    repo.gate!.complete();
    repo.gate = null;
    await tester.pumpAndSettle();
    expect(repo.probes, 2,
        reason: 'إشارتين اتأجلوا = إعادة واحدة، مش إعادتين');
  });
}

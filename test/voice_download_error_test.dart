import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_voice_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// الدوس على التشغيل والملف مش راضي ينزل: لازم يرد على المستخدم.
///
/// قبل كده `MediaCache.get` كانت من غير `try/catch`، والخطأ بيتاكل في
/// `unawaited` — المستخدم بيدوس على الزرار الأصفر ومفيش أي حاجة بتحصل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('فشل التنزيل بيقول للمستخدم بدل ما يبان الزرار بايظ',
      (tester) async {
    MediaCache.debugResolver = (String path, String? bucketId) async {
      throw Exception('network down');
    };
    addTearDown(() => MediaCache.debugResolver = null);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 800);
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'v1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: '',
            type: 'voice',
            createdAt: DateTime(2026, 12, 20, 10, 30),
            metadata: <String, dynamic>{
              'path': 'chat/1/me/voice_1.m4a',
              'mime': 'audio/mp4',
              'duration': 12,
            },
          ),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(ChatVoiceBubble), findsOneWidget,
        reason: 'الفقاعة الصوتية مش ظاهرة');

    await tester.tap(find.byType(ChatVoiceBubble));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('الملف الصوتي مش راضي ينزل — جرّب تاني'),
      findsOneWidget,
      reason: 'فشل التنزيل عدا من غير أي رد للمستخدم',
    );
  });
}

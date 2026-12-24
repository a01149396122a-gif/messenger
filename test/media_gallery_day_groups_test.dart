import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// شبكة الوسائط بتتجمّع باليوم زي واتساب: عنوان يوم فوق كل مجموعة،
/// مش شبكة واحدة متصلة من غير أي تاريخ.
ChatMessage media(String id, int seq, DateTime at) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: '',
      type: 'image',
      createdAt: at,
      metadata: <String, dynamic>{'path': 'chat-media/$id'},
    );

void main() {
  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/assets/avatars/man1.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  testWidgets('عنوان اليوم ظاهر فوق كل مجموعة', (tester) async {
    final now = DateTime.now();
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          media('a', 4, now),
          media('b', 3, now.subtract(const Duration(days: 1))),
          media('c', 2, now.subtract(const Duration(days: 5))),
          media('d', 1, now.subtract(const Duration(days: 5, hours: 1))),
        ],
      },
    );

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatMediaGalleryScreen(
          repository: repo,
          chatId: 'chat-1',
          chatTitle: 'محادثة',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('اليوم'), findsOneWidget);
    expect(find.text('أمس'), findsOneWidget);
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// شبكة الوسائط بتتجمّع بعناوين زي الفيديو المرجعي: «الحديثة» /
/// «الشهر الماضي» / اسم الشهر — بدل عناوين الأيام («اليوم»/«أمس»).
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

  group('عنوان المجموعة', () {
    final DateTime now = DateTime(2026, 12, 24, 10);

    test('آخر أسبوع = الحديثة', () {
      expect(gallerySectionLabel(DateTime(2026, 12, 24), now: now), 'الحديثة');
      expect(gallerySectionLabel(DateTime(2026, 12, 18), now: now), 'الحديثة');
    });

    test('الشهر اللي فات = الشهر الماضي', () {
      expect(gallerySectionLabel(DateTime(2026, 11, 2), now: now),
          'الشهر الماضي');
    });

    test('أقدم من كده = اسم الشهر', () {
      expect(gallerySectionLabel(DateTime(2026, 10, 15), now: now), 'أكتوبر');
    });

    test('سنة تانية = الشهر والسنة', () {
      expect(gallerySectionLabel(DateTime(2025, 10, 15), now: now),
          'أكتوبر ٢٠٢٥');
    });
  });

  testWidgets('عناوين المجموعات ظاهرة فوق الشبكة', (tester) async {
    final DateTime now = DateTime.now();
    final DateTime lastMonth = DateTime(now.year, now.month - 1, 15);
    final DateTime older = DateTime(now.year, now.month - 2, 10);
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          media('a', 4, now),
          media('b', 3, now.subtract(const Duration(days: 3))),
          media('c', 2, lastMonth),
          media('d', 1, older),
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

    expect(find.text('الحديثة'), findsOneWidget);
    expect(find.text('الشهر الماضي'), findsOneWidget);
    expect(find.text(gallerySectionLabel(older)), findsOneWidget);
  });
}

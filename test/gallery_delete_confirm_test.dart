import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/errors/server_messages.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// حذف جماعي من «جميع الوسائط».
///
/// قبل الإصلاح: الزرار كان بينادي `delete_message_for_everyone` لكل عنصر
/// محدد على طول، من غير أي تأكيد ومن غير تراجع — والمسار العادي في
/// المحادثة بيسأل دايمًا. تحديد غلطة واحدة كان كفاية إن صور تتشال من عند
/// كل اللي في المحادثة. وكمان أول فشل كان بيوقف اللوب ويقول «مش قادر
/// أحذف» بعد ما جزء اتحذف فعلًا.
ChatMessage media(String id, int seq) => ChatMessage(
  id: id,
  chatId: 'chat-1',
  seq: seq,
  senderId: 'me',
  content: '',
  type: 'image',
  createdAt: DateTime.now().subtract(Duration(minutes: seq)),
  metadata: <String, dynamic>{'path': 'chat-media/$id', 'mime': 'image/png'},
);

/// ريبو بيفشل في عنصر واحد بس (زي صورة أقدم من نافذة الحذف).
class _PartialRepo extends FakeRepository {
  _PartialRepo({required super.messages});

  final List<String> deleted = <String>[];

  @override
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('deleteMessage:$messageId');
    if (messageId == 'b') {
      throw MessageGoneException('وقت الحذف خلص');
    }
    deleted.add(messageId);
  }
}

void main() {
  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/fixtures/pink.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  Future<FakeRepository> open(
    WidgetTester tester, {
    FakeRepository? repo,
  }) async {
    final FakeRepository repository =
        repo ??
        FakeRepository(
          messages: <String, List<ChatMessage>>{
            'chat-1': <ChatMessage>[
              media('a', 1),
              media('b', 2),
              media('c', 3),
            ],
          },
        );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatMediaGalleryScreen(
          repository: repository,
          chatId: 'chat-1',
          chatTitle: 'محادثة',
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  Finder tile(String id) => find.byKey(ValueKey<String>('media-tile-$id'));
  Finder deleteButton() => find.byTooltip('حذف');
  List<String> deletes(FakeRepository repo) =>
      repo.calls.where((String c) => c.startsWith('deleteMessage:')).toList();

  testWidgets('الحذف الجماعي بيسأل الأول وبيعرض العدد', (tester) async {
    final repo = await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(tile('b'));
    await tester.pumpAndSettle();
    expect(find.text('٢'), findsOneWidget);

    await tester.tap(deleteButton());
    await tester.pumpAndSettle();

    // السؤال ظهر، وفيه العدد، ومفيش أي حذف اتبعت للسيرفر.
    expect(find.text('حذف ٢ عناصر للجميع'), findsOneWidget);
    expect(deletes(repo), isEmpty);

    // «إلغاء» = مفيش حذف والتحديد باقي.
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(deletes(repo), isEmpty);
    expect(find.text('٢'), findsOneWidget);
  });

  testWidgets('التأكيد بينفّذ الحذف على كل المحدد', (tester) async {
    final repo = await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(tile('b'));
    await tester.pumpAndSettle();

    await tester.tap(deleteButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    expect(deletes(repo), <String>['deleteMessage:a', 'deleteMessage:b']);
    expect(find.text('اتحذف'), findsOneWidget);
  });

  testWidgets('فشل جزء: الرسالة بتقول كم اتحذف فعلًا', (tester) async {
    final repo = _PartialRepo(
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[media('a', 1), media('b', 2)],
      },
    );
    await open(tester, repo: repo);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(tile('b'));
    await tester.pumpAndSettle();

    await tester.tap(deleteButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    expect(repo.deleted, <String>['a']);
    // «اتحذف ١ من ٢» — مش «مش قادر أحذف» بعد ما واحد اتحذف فعلًا.
    expect(find.textContaining('اتحذف ١ من ٢'), findsOneWidget);
    expect(find.textContaining('مش قادر أحذف'), findsNothing);
  });
}

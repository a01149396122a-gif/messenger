import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// توصيل عارض المعرض بالرسالة: العارض لازم يعرف هو بيعرض أنهي رسالة،
/// وإلا ميقدرش يعمل عليها نجمة/تحويل/حذف لما أزرار الفريم توصل.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatMessage _image(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: '',
      type: 'image',
      createdAt: DateTime(2026, 12, 20, 10, 30),
      metadata: <String, dynamic>{
        'path': '/tmp/$id.jpg',
        'thumb': '/tmp/$id-thumb.jpg',
      },
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[_image('m1', 1)],
    },
  );
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatMediaGalleryScreen(
      repository: repo,
      chatId: 'chat-1',
      chatTitle: 'سارة',
    ),
  ));
  // pumpAndSettle بيعلّق على شاشة فيها سكيليتون صور (هياكل بتحرك للأبد)،
  // فبنضخّ عدد ثابت من الفريمات.
  await _settle(tester);
  return repo;
}

/// بديل pumpAndSettle: سكيليتون المعرض بيفضل يتحرك فالتست بيعلّق.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('العارض بياخد الرسالة نفسها من المعرض', (WidgetTester tester) async {
    await _pump(tester);
    final Finder tile = find.byKey(const ValueKey<String>('media-tile-m1'));
    expect(tile, findsOneWidget, reason: 'بلاطة الصورة مش ظاهرة');
    await tester.tap(tile);
    await _settle(tester);
    final MediaViewer viewer =
        tester.widget<MediaViewer>(find.byType(MediaViewer));
    expect(viewer.items, hasLength(1));
    expect(viewer.items.first.message?.id, 'm1',
        reason: 'العنصر لازم يشيل مرجع الرسالة');
    expect(viewer.onStar, isNotNull,
        reason: 'النجمة لازم تكون موصّلة من المعرض');
    expect(tester.takeException(), isNull);
  });

  testWidgets('onStar بيعمل نجمة فعلًا في الريبو', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey<String>('media-tile-m1')));
    await _settle(tester);
    final MediaViewer viewer =
        tester.widget<MediaViewer>(find.byType(MediaViewer));
    final bool changed = await viewer.onStar!(viewer.items.first.message!);
    expect(changed, isTrue);
    expect(repo.starred.contains('m1'), isTrue,
        reason: 'النجمة لازم توصل للريبو مش تفضل في الواجهة');
  });
}

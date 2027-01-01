import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

ChatMessage image({
  required String id,
  required int seq,
  double? width,
  double? height,
  String path = 'chat-media/p.jpg',
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      type: 'image',
      content: '',
      createdAt: DateTime(2026, 12, 20, 10, 30),
      metadata: <String, dynamic>{
        'path': path,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      },
    );

/// فقاعة الصورة لازم تحجز ارتفاعها من أول فريم. قبل كده كانت 150px ثابتة،
/// فلما الصورة تتحمّل (نسبة مختلفة) المحتوى كله بيقفز.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester, List<ChatMessage> messages) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {'chat-1': messages},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    // فريم واحد: الصورة لسه ما اتحمّلتش، وده بالظبط الوقت اللي بنقيس فيه.
    await tester.pump();
  }

  for (final c in const <List<double?>>[
    <double?>[800, 1200], // طولية 2:3 → أطول من السقف، قص عند 320
    <double?>[1200, 800], // عرضية 3:2
    <double?>[1400, 500], // عريضة جدًا 2.8:1 — لازم تترسم كاملة مش مقصوصة
    <double?>[300, 200], // صغيرة — الفقاعة تاخد عرضها الفعلي
    <double?>[null, null], // ميتاداتا ناقصة → مقاس الصورة الحقيقي
  ]) {
    testWidgets('ارتفاع الفقاعة محجوز — ${c[0]}x${c[1]}', (tester) async {
      await pump(tester, <ChatMessage>[
        image(id: 'm1', seq: 1, width: c[0], height: c[1]),
      ]);

      final w = c[0];
      final h = c[1];
      final known = w != null && h != null && w > 0 && h > 0;
      final box = tester.getSize(find.byType(ClipRRect).last);
      if (!known) {
        // ميتاداتا ناقصة: الصندوق بيسيب الصورة بمقاسها (سقف 262) بدل
        // ما يحشرها في 4:3 ويسيب فراغ حواليها.
        expect(box.width, lessThanOrEqualTo(262));
        return;
      }
      final boxWidth = w.clamp(120.0, 262.0);
      final expectedHeight = (boxWidth * (h / w)).clamp(0.0, 320.0);
      expect(box.width, closeTo(boxWidth, 0.5),
          reason: 'العرض ${box.width} بدل $boxWidth');
      expect(box.height, closeTo(expectedHeight, 0.5),
          reason: 'الارتفاع المحجوز ${box.height} بدل $expectedHeight');
    });
  }
}

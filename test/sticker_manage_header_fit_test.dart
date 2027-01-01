// هيدر شيت «إدارة الملصقات» على تليفون ٣٩٠: خمسة أزرار + عنوان، من غير
// طفح. كان بيطفح ٢٢ بكسل على اليمين (RenderFlex overflowed) وآخر زرار
// كان مقصوص ومش بيتدوس.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('شيت إدارة الملصقات: الأزرار الخمسة كاملة على ٣٩٠',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await _settle(tester);

    await tester.tap(find.byTooltip('ملصقات وإيموجي').first);
    await _settle(tester);
    final Finder manage = find.byTooltip('إدارة الحزم وإضافة ملصقات');
    expect(manage, findsOneWidget, reason: 'زر «إدارة» مش موجود في اللوحة');
    await tester.tap(manage);
    await _settle(tester);

    // العنوان + الأزرار الخمسة: الأخيرة · استيراد · حزمة واتساب · مجلد · إنشاء
    expect(find.text('إدارة الملصقات'), findsOneWidget);
    expect(find.text('الأخيرة'), findsWidgets);
    expect(find.text('استيراد'), findsWidgets);
    expect(find.byTooltip('حزمة واتساب (.wastickers)'), findsOneWidget);
    expect(find.byTooltip('استيراد من مجلد واتساب'), findsOneWidget);

    // **ده الفحص الحقيقي:** طفح في الـlayout بيرفع استثناء في التست.
    expect(tester.takeException(), isNull,
        reason: 'شيت الإدارة بيطفح على ٣٩٠ — الأزرار مش كلها داخلة الشاشة');

    // وكل زرار لازم يكون جوه حدود الشاشة فعلًا، مش مقصوص على الحافة.
    for (final Finder f in <Finder>[
      find.byTooltip('حزمة واتساب (.wastickers)'),
      find.byTooltip('استيراد من مجلد واتساب'),
    ]) {
      final Rect r = tester.getRect(f);
      expect(r.left, greaterThanOrEqualTo(-0.5),
          reason: 'الزرار خارج الشاشة على الشمال');
      expect(r.right, lessThanOrEqualTo(390.5),
          reason: 'الزرار خارج الشاشة على اليمين');
    }
  });
}

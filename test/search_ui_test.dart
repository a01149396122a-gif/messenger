import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// 54: حقل البحث اتجاهه لازم يكون rtl (كان بيلتزم اتجاه الـAppBar فالنص
/// العربي بيتقص من اليمين).
/// 56: chips البحث كانت آخر واحدة مقطوعة على 360 من غير إشارة تمرير.
/// 55: تظليل الكلمة المطابقة في نتايج البحث كان ناقص في القايمة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<FakeRepository> pump(WidgetTester tester, {double width = 360}) async {
    // مستخدم عادي (مش أول فتح): حوار إعفاء البطارية ما بيفتحش فوق القايمة،
    // والمحادفوظات موجودة أصلاً فمفيش إنشاء تلقائي.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: <ChatSummary>[savedChatSummary(), groupChat(), directChat()],
      messages: {
        'group-1': <ChatMessage>[
          message(id: 'm1', chatId: 'group-1', seq: 1, content: 'حمل الصور بكرة'),
        ],
      },
    );
    // التطبيق عربي واتجاهه RTL (MaterialApp في التطبيق بيحدد اللغة)؛
    // التست بيبني MaterialApp عريان، فبنحدد الاتجاه صريح هنا.
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child:
            ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
      ),
    ));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('حقل البحث rtl ومحاذاته يمين', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.textDirection, TextDirection.rtl);
    // في RTL المحاذاة الصح start، وهي اللي بتقع يمين.
    expect(field.textAlign, TextAlign.start);
  });

  testWidgets('كل chips البحث ظاهرة على ٣٦٠', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'حمل');
    // البحث بيستنى 400ms (debounce) قبل ما يطلب.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // آخر chip في الصف — كانت بتتقص عند الحافة الشمال.
    final chip = find.text('صوت');
    expect(chip, findsOneWidget);
    final rect = tester.getRect(chip);
    expect(rect.left, greaterThanOrEqualTo(0),
        reason: 'آخر chip طالع بره الشاشة (x=${rect.left})');
    expect(rect.right, lessThanOrEqualTo(360));
  });

  testWidgets('الكلمة المطابقة متظللة في نتيجة البحث', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'حمل');
    // البحث بيستنى 400ms (debounce) قبل ما يطلب.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // بنلف على كل RichText في الشاشة وندور على span بخلفية.
    var found = false;
    for (final widget in tester.widgetList<RichText>(find.byType(RichText))) {
      final span = widget.text;
      if (span is! TextSpan) continue;
      for (final child in span.children ?? const <InlineSpan>[]) {
        if (child is TextSpan && child.style?.backgroundColor != null) {
          found = true;
        }
      }
    }
    expect(found, isTrue, reason: 'مفيش أي تظليل للكلمة المطابقة في النتيجة');
  });
}

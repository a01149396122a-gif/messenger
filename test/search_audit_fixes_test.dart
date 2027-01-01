import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/features/common/highlighted_text.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// فلتر النوع: «صور» مع بحث فاضي بيرجّع وسايط المحادثة بس، والبحث النصي
/// بيحترم الفلتر.
///
/// التأكيد القديم كان **سلبي بس**: `findsNothing` للرسالة النصية وللصورة.
/// لو الفلتر رجّع صفر نتايج (العيب الكامل) التستين بيعدّوا. وكمان مع كلمة
/// بحث، الصف بيتظلل بـ`Text.rich`، فـ`find.text` مايشوفهوش أصلاً — يعني
/// التأكيد التاني كان مستحيل الفشل. هنا بنسأل على الصفوف نفسها (بمحتواها
/// الحقيقي) وبنثبت إن النتيجة الصح ظاهرة، مش بس إن الغلط مش ظاهر.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ChatMessage msg(String id, int seq, String body, String type) => ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: 'friend',
        content: body,
        type: type,
        createdAt: DateTime(2026, 12, 22, 10, seq),
      );

  final List<ChatMessage> history = <ChatMessage>[
    msg('m1', 1, 'رسالة عن الشغل', 'text'),
    msg('m2', 2, 'صورة من الرحلة', 'image'),
  ];

  /// صف نتيجة بالظبط: النص اللي الصف بيعرضه. `HighlightedText` بيرسم
  /// `Text.rich` لما فيه كلمة مطابقة، فالبحث بالـ`find.text` مش بيلاقيه.
  Finder row(String content) => find.byWidgetPredicate(
        (Widget w) => w is HighlightedText && w.text == content,
      );

  Future<void> open(WidgetTester tester, FakeRepository repo) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: SearchMessagesSheet(
            repository: repo,
            chatId: 'chat-1',
            localMessages: history,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('بحث فاضي مع فلتر نوع مش بيرجّع رسايل مش من النوع',
      (tester) async {
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{'chat-1': history},
    );
    await open(tester, repo);

    // اختيار «صور» من غير كلمة: القايمة بتبقى وسايط المحادثة بس.
    await tester.tap(find.text('صور'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // ١) الصورة ظاهرة — ده التأكيد اللي كان ناقص.
    expect(row('صورة من الرحلة'), findsOneWidget,
        reason: 'وسيط المحادثة من النوع المختار لازم يظهر');
    // ٢) والرسالة النصية مش ظاهرة.
    expect(row('رسالة عن الشغل'), findsNothing,
        reason: 'الفلتر بيقصي اللي مش من النوع');
    // ٣) والنتيجة واحدة بالظبط: مش «صفر نتايج» ومش كل الرسايل.
    expect(find.byType(ListTile), findsOneWidget);
  });

  testWidgets('البحث المحلي بيحترم فلتر النوع', (tester) async {
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{'chat-1': history},
    );
    await open(tester, repo);

    // ضابط: نفس الكلمة من غير فلتر بترجّع الرسالة النصية. من غير السطر ده
    // «مش ظاهرة» ممكن يكون لأن البحث نفسه مش لاقيها.
    await tester.enterText(find.byType(TextField), 'رسالة');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(row('رسالة عن الشغل'), findsOneWidget,
        reason: 'ضابط: الكلمة بتلاقي الرسالة النصية قبل ما نختار نوع');

    // دلوقتي فلتر «صور» مع نفس الكلمة: الرسالة النصية لازم تختفي.
    await tester.tap(find.text('صور'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(row('رسالة عن الشغل'), findsNothing,
        reason: 'الرسالة النصية مطابقة للكلمة لكن مش من النوع المختار');
    expect(find.byType(ListTile), findsNothing,
        reason: 'مفيش وسايط بتطابق الكلمة دي، فالقايمة فاضية');
  });
}

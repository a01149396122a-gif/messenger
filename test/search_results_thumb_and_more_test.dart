import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// ورقة «كل النتايج»: مصغّرة لنتايج الصور، وزرار «حمّل نتايج أكتر» ظاهر
/// فوق الكيبورد.
ChatMessage _msg(String id, int seq, String body, {String type = 'text'}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: body,
      type: type,
      createdAt: DateTime(2026, 12, 22, 10, seq % 60),
      metadata: type == 'image'
          ? <String, dynamic>{
              'path': 'chat-1/$id.jpg',
              'thumb': 'chat-1/${id}_thumb.jpg',
            }
          : null,
    );

Future<void> _open(
  WidgetTester tester,
  FakeRepository repo, {
  required List<ChatMessage> messages,
  double keyboard = 0,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // لو أي حاجة رجّعت التركيز للحقل في نص التست، بنفكّه قبل ما الشجرة
  // تتفكك — فلاتر بيرمي «unfinished batch edits» على جلسة تحرير مفتوحة.
  addTearDown(() => FocusManager.instance.primaryFocus?.unfocus());

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          // الأب محدود بارتفاع الشاشة (٤٠٠×٨٠٠) و`viewInsets` بتحاكي
          // الكيبورد — الشيت بيقيس نفسه من ده. مفيش scrollable حواليه:
          // أي viewport هنا بيبعت للـScaffold ارتفاع غير محدود ويضرب
          // RenderCustomMultiChildLayoutBox ... infinite size.
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: Scaffold(
        body: SearchMessagesSheet(
          repository: repo,
          chatId: 'chat-1',
          localMessages: messages,
        ),
      ),
    ),
  );
  await tester.pump();
}

/// كتابة الاستعلام من غير `tester.enterText`.
///
/// `enterText` بيفتح جلسة IME كاملة (وصل + batch edit) وبيسيبها مفتوحة لو
/// التست خلص وهي شغالة، وفلاتر بيرمي «unfinished batch edits». اللي
/// المستخدم بيعمله فعلًا هو: الكنترولر بيتغيّر + `onChanged` بيتنادى —
/// وده اللي بنعمله هنا بالظبط.
Future<void> _search(WidgetTester tester, String text) async {
  final TextField field = tester.widget<TextField>(find.byType(TextField));
  field.controller!.text = text;
  field.onChanged!(text);
  // ٣٥٠ms تأخير البحث + رد المستودع.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

/// قفل الشيت قبل نهاية التست (تفكيك نظيف للشجرة).
Future<void> _close(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('نتيجة صورة في «كل النتايج» ليها مصغّرة مش سطر نص بس',
      (tester) async {
    final image = _msg('m1', 1, 'صورة من الرحلة', type: 'image');
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[image],
      },
    );
    await _open(tester, repo, messages: <ChatMessage>[image]);

    await _search(tester, 'الرحلة');

    expect(
      find.byKey(const ValueKey<String>('search-thumb-m1')),
      findsOneWidget,
      reason: 'صف الصورة لازم يعرض مصغّرة',
    );

    await _close(tester);
  });

  testWidgets('«حمّل نتايج أكتر» ظاهر فوق الكيبورد وبيجيب صفحة تانية',
      (tester) async {
    final messages = <ChatMessage>[
      for (int i = 1; i <= 50; i++) _msg('m$i', i, 'تقرير رقم $i'),
    ];
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{'chat-1': messages},
    );
    await _open(
      tester,
      repo,
      messages: messages,
      keyboard: 300,
    );

    await _search(tester, 'تقرير');

    final button = find.text('حمّل نتايج أكتر');
    expect(button, findsOneWidget, reason: 'صفحة كاملة = فيه احتمال نتايج بعدها');

    // الكيبورد بيغطي آخر ٣٠٠ من ٨٠٠، فالزرار لازم يبقى فوقيهم.
    expect(
      tester.getRect(button).bottom,
      lessThanOrEqualTo(501),
      reason: 'الزرار ما يقعش تحت الكيبورد',
    );

    final before =
        repo.calls.where((String c) => c.startsWith('searchMessages:')).length;
    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    final after =
        repo.calls.where((String c) => c.startsWith('searchMessages:')).length;
    expect(after, greaterThan(before), reason: 'الدوسة بتطلب صفحة أكبر فعلًا');

    await _close(tester);
  });
}

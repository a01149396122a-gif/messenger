// شريط البحث في الهيدر: عدّاد + سهمين ينقلوا بين النتايج ويحددوها.
//
// قبل الفيكس كان البحث شيت بقايمة، مفيش بار في الهيدر ولا عدّاد ولا سهمين.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

String _counter(int i, int total) =>
    '${Ar.number(i)} من ${Ar.number(total)}';

Future<FakeRepository> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final chat = groupChat();
  final messages = <ChatMessage>[
    // ٣ رسايل فيها «عقد» في مواضع مختلفة، وواحدة صورة.
    ChatMessage(
      id: 'm1',
      chatId: chat.id,
      seq: 60,
      senderId: 'friend',
      content: 'عقد الإيجار الجديد',
      type: 'text',
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ),
    ChatMessage(
      id: 'm2',
      chatId: chat.id,
      seq: 40,
      senderId: 'me',
      content: 'عقد الإيجار القديم',
      type: 'text',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    ChatMessage(
      id: 'm3',
      chatId: chat.id,
      seq: 20,
      senderId: 'friend',
      content: 'عقد الشقة',
      type: 'text',
      createdAt: DateTime.now().subtract(const Duration(days: 4)),
    ),
    for (var i = 1; i <= 12; i++)
      ChatMessage(
        id: 'f$i',
        chatId: chat.id,
        seq: i,
        senderId: 'friend',
        content: 'رسالة عادية $i',
        type: 'text',
        createdAt: DateTime.now().subtract(Duration(days: 5, minutes: i)),
      ),
  ];
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{chat.id: messages},
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  await tester.pumpAndSettle();
  // البحث بقى في قائمة ⋮ زي واتساب (ماكانش أيقونة في الهيدر).
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
  // الليبل بقى «بحث»، والمفتاح الثابت (`chat_screen.dart:10372`) هو اللي
  // بيفضل صح لو الصياغة اتغيّرت تاني.
  await tester.tap(find.byKey(const ValueKey<String>('chat_menu_search')));
  await tester.pumpAndSettle();
  return repo;
}

/// حقل البحث بالتحديد — الشات فيه **٢** `TextField`: حقل البحث في الهيدر
/// (hint «دوّر في الرسايل») والكومبوزر تحت (hint «رسالة»). `TextField.last`
/// كان بيقع على الكومبوزر، فالنص بيتكتب في الرسالة والبحث مايبدأش خالص.
Finder get _searchField => find.descendant(
      of: find.byType(ChatSearchBar),
      matching: find.byType(TextField),
    );

Future<void> _type(WidgetTester tester, String q) async {
  await tester.enterText(_searchField, q);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('البار بيفتح في الهيدر من غير عدّاد قبل أي بحث', (tester) async {
    await _open(tester);
    // الكومبوزر عنده TextField كمان، فالحقل بنعرفه من الـhint.
    expect(find.text('دوّر في الرسايل'), findsOneWidget);
    // «مفيش نتايج» قبل ما المستخدم يكتب حاجة مش خبر — كانت بتقعد فوق
    // الفلاتر من أول ما وضع البحث يفتح (عيب تدقيق ٢٦ ديسمبر).
    expect(find.text('مفيش نتايج'), findsNothing);
    // مفيش شيت: الهيدر نفسه بقى شريط البحث.
    expect(find.byTooltip('النتيجة اللي تحت'), findsOneWidget);
    expect(find.byTooltip('النتيجة اللي فوق'), findsOneWidget);
  });

  testWidgets('السهمين بينقلوا بين النتايج والعدّاد بيتحرك', (tester) async {
    await _open(tester);
    await _type(tester, 'عقد');
    expect(find.text(_counter(1, 3)), findsOneWidget);

    await tester.tap(find.byTooltip('النتيجة اللي تحت'));
    await tester.pumpAndSettle();
    expect(find.text(_counter(2, 3)), findsOneWidget,
        reason: 'السهم تحت بينقل للنتيجة التانية');

    await tester.tap(find.byTooltip('النتيجة اللي تحت'));
    await tester.pumpAndSettle();
    expect(find.text(_counter(3, 3)), findsOneWidget);

    await tester.tap(find.byTooltip('النتيجة اللي فوق'));
    await tester.pumpAndSettle();
    expect(find.text(_counter(2, 3)), findsOneWidget,
        reason: 'السهم فوق بيرجّع للنتيجة اللي قبلها');
  });

  testWidgets('السهم بيمشي على النتايج بالترتيب الصح', (tester) async {
    await _open(tester);
    await _type(tester, 'عقد');
    // الرسايل نفسها معروضة في الشات أصلًا، فظهور نصها مش دليل إن البحث
    // اشتغل. العدّاد هو الدليل: لازم يقول ١ من ٣.
    expect(find.text(_counter(1, 3)), findsOneWidget,
        reason: 'البحث لازم يكون بدأ قبل ما نقيس الترتيب');
    // الأحدث الأول: «عقد الإيجار الجديد» (seq 60).
    expect(find.text('عقد الإيجار الجديد'), findsOneWidget);

    await tester.tap(find.byTooltip('النتيجة اللي تحت'));
    await tester.pumpAndSettle();
    // النتيجة التانية على الشاشة بعد القفزة.
    expect(find.text('عقد الإيجار القديم'), findsOneWidget);
  });

  testWidgets('فلتر النوع بيغيّر العدّاد', (tester) async {
    await _open(tester);
    await _type(tester, 'عقد');
    expect(find.text(_counter(1, 3)), findsOneWidget);

    // مفيش صور فيها «عقد»: العدّاد بيقول مفيش نتايج.
    await tester.tap(find.widgetWithText(ChoiceChip, 'صور'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش نتايج'), findsOneWidget);
  });
}

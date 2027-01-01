// تلات حاجات اتنقلت لسلوك واتساب نفسه:
// ١) زرار الكاميرا بيفتح الكاميرا مش شيت المرفقات.
// ٢) المحادثة المكتومة: ⋮ بيفضل ⋮، والجرس المشطوب جنب الاسم.
// ٣) الحذف بندين: «حذف للجميع» جوه النافذة، و«حذف عندي» دايمًا.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<FakeRepository> _open(
  WidgetTester tester, {
  ChatSummary? chat,
  String senderId = 'friend',
}) async {
  final c = chat ?? directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[c],
    messages: <String, List<ChatMessage>>{
      c.id: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: c.id,
          seq: 1,
          senderId: senderId,
          content: 'أهلاً بيك',
          type: 'text',
          // نافذة «حذف للجميع» من السيرفر: موجودة على رسالتي أنا.
          deleteEveryoneUntil: senderId == 'me'
              ? DateTime.now().add(const Duration(hours: 48))
              : null,
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ],
    },
  );
  await tester.pumpWidget(_app(repo, c));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('زرار الكاميرا بيفتح الكاميرا مش شيت الإرفاق', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('كاميرا'));
    await tester.pumpAndSettle();

    // شيت الإرفاق بيعرض «إرفاق» و«صورة من المعرض». لو الكاميرا فتحته،
    // هما الاتنين هيبقوا موجودين.
    expect(find.text('إرفاق'), findsNothing,
        reason: 'زرار الكاميرا مش المفروض يفتح شيت المرفقات');
    expect(find.text('صورة من المعرض'), findsNothing);
  });

  testWidgets('زرار المشبك بيفتح شرائح المرفقات — مفيش شيت ميت', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('مرفقات'));
    await tester.pumpAndSettle();
    // ورقة المرفقات هي اللي بتفتح، وفيها «الصور ومقاطع الفيديو» اللي
    // بياخد صور وفيديو (attach_sheet.dart:161-204).
    expect(find.text('الصور ومقاطع الفيديو'), findsOneWidget);
    expect(find.text('مستند'), findsOneWidget);
    expect(find.text('الكاميرا'), findsOneWidget);
    // شيت الإرفاق القديم اتشال: بنوده مش موجودة ومحدش بيوصله.
    expect(find.text('إرفاق'), findsNothing);
    expect(find.text('التقاط صورة'), findsNothing);
    expect(find.text('فيديو من المعرض'), findsNothing);
  });

  testWidgets('محادثة مكتومة: ⋮ بيفضل ⋮ والجرس المشطوب جنب الاسم',
      (tester) async {
    final repo = await _open(tester);
    // قبل الكتم.
    expect(find.byIcon(Icons.more_vert), findsOneWidget);
    expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);

    // نكتم من قائمة المحادثة نفسها.
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('٨ ساعات'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('setChatMute')), isNotEmpty);

    // بعد الكتم: زرار القائمة زي ما هو، والجرس بقى مؤشر جنب الاسم.
    expect(find.byIcon(Icons.more_vert), findsOneWidget,
        reason: '⋮ مبيتحولش لجرس — الزرار بيفضل يقول إنه بيفتح قائمة');
    expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget,
        reason: 'حالة الكتم لازم تبان كأيقونة صغيرة جنب الاسم');

    // والقائمة لسه بتفتح منه.
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء الكتم'), findsOneWidget);
  });

  testWidgets('الحذف: رسالتي أنا — «للجميع» موجود كمان مش «عندي» بس',
      (tester) async {
    // النص التاني للقاعدة: رسالتي أنا لازم يظهرلها «حذف للجميع» (ونافذة
    // السيرفر مفتوحة)، وإلا التست اللي فوق (الغياب بس) بيعدّي لو الزر
    // مش موجود في أي حالة أصلًا.
    final repo = await _open(tester, senderId: 'me');
    await tester.longPress(find.text('أهلاً بيك'));
    await tester.pumpAndSettle();
    final Finder overflow = find.byIcon(Icons.more_vert);
    if (overflow.evaluate().isNotEmpty) {
      await tester.tap(overflow.last);
      await tester.pumpAndSettle();
    }

    expect(find.text('حذف للجميع'), findsOneWidget,
        reason: 'رسالتي أنا ونافذة الحذف مفتوحة — البند لازم يظهر');
    expect(find.text('حذف عندي'), findsOneWidget);

    await tester.tap(find.text('حذف للجميع'));
    await tester.pumpAndSettle();
    expect(find.text('حذف الرسالة'), findsOneWidget);
    await tester.tap(find.text('حذف للجميع').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(repo.calls.where((c) => c == 'deleteMessage:m1').length, 1,
        reason: '«للجميع» لازم يمشي على deleteMessage');
  });

  testWidgets('الحذف: رسالة الطرف التاني — «عندي» بس، ومفيش «للجميع»',
      (tester) async {
    final repo = await _open(tester);
    await tester.longPress(find.text('أهلاً بيك'));
    await tester.pumpAndSettle();
    final Finder overflow = find.byIcon(Icons.more_vert);
    if (overflow.evaluate().isNotEmpty) {
      await tester.tap(overflow.last);
      await tester.pumpAndSettle();
    }

    // الرسالة دي من الطرف التاني في محادثة فردية: «حذف للجميع» مش مسموح
    // (chat_screen.dart:6157 — بيظهر لمشرف جروب بس)، و«حذف عندي» هو المتاح.
    expect(find.text('حذف للجميع'), findsNothing,
        reason: '«حذف للجميع» على رسالة الطرف التاني في الفردية = مسح لرسالة حد تاني');
    expect(find.text('حذف عندي'), findsOneWidget);

    // البند بيفتح دايلوج التأكيد، والقرار النهائي جواه (chat_screen.dart:5696).
    await tester.ensureVisible(find.text('حذف عندي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف عندي'));
    await tester.pumpAndSettle();
    expect(find.text('حذف الرسالة'), findsOneWidget, reason: 'دايلوج التأكيد مافتحش');
    expect(find.text('حذف للجميع'), findsNothing,
        reason: 'الدايلوج عرض «للجميع» على رسالة مش بتاعتي');

    await tester.tap(find.text('حذف عندي'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1,
        reason: '«عندي» لازم يمشي على deleteMyMessages');
    expect(repo.calls.where((c) => c == 'deleteMessage:m1'), isEmpty,
        reason: '«عندي» ممنوع يمسح الرسالة عند الطرف التاني');
  });
}

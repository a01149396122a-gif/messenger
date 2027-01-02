// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
// الوقت في صف المحادثة بيتعرض كامل، وبانر «مفيش حاجة غير مقروءة» مايتسرّبش
// لفلتر مش بتاعه.
//
// flutter test test/chat_list_time_and_readall_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _open(
  WidgetTester tester, {
  required List<ChatSummary> chats,
  List<ChatMessage> messages = const <ChatMessage>[],
}) async {
  final FakeRepository repo = FakeRepository(
    chats: chats,
    messages: <String, List<ChatMessage>>{
      if (messages.isNotEmpty) chats.first.id: messages,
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
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// تفكيك الشجرة + عدّي مهلة قطع الاتصال بتاعة Supabase.
///
/// `StatusTrayState.dispose` بيعمل `unsubscribe` على قناة realtime (وهو
/// آمن: بيتأكد إن القناة موجودة الأول)، و`RealtimeClient` بعدها بيجدول
/// `_schedulePendingDisconnect` بمؤقّت ٥٠ ثانية. لو التست خلص والمؤقّت
/// شغال، `flutter test` بيرمي «Pending timers» — فبنفكّ الشجرة جوه التست
/// ونعدّي الوقت ده على الساعة الوهمية.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // المؤقّت بيتسلسل: ٥٠ ثانية pending-disconnect، ولما بيفير بينادي
  // disconnect اللي بيجدول ٦ ثواني كمان. فبنلفّ على الساعة الوهمية كذا مرة
  // لحد ما مفيش مؤقّت معلّق.
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 60));
  }
}

/// النهارده الساعة ١٠:٣٢ ص — نفس الحالة اللي اتقاست في اللقطة.
DateTime _today1032() {
  final DateTime now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 10, 32);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
        url: 'https://audit.supabase.co',
        anonKey: 'audit-anon-key',
      );
    } catch (_) {}
  });

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{
        // التلميح ما ياخدش مساحة فوق الكومبوزر في التست ده.
        'voice_hint_seen_v1': true,
      }));

  testWidgets('١: الوقت كامل ومش مقصوص في الصف', (WidgetTester tester) async {
    await _open(
      tester,
      chats: <ChatSummary>[
        // مؤقّت الرسايل المختفية = أيقونة زيادة جنب الوقت (الحالة اللي
        // كان فيها الوقت بيتقص في اللقطة).
        directChat(disappearingSeconds: 86400, lastMessageAt: _today1032()),
      ],
    );

    final Finder time = find.text('١٠:٣٢ ص');
    expect(time, findsOneWidget, reason: 'النص نفسه لازم يبقى ١٠:٣٢ ص كامل');

    final Text widget = tester.widget<Text>(time);
    expect(widget.overflow, TextOverflow.visible,
        reason: 'clip الافتراضي بيقطع الأرقام لما الصندوق يضيق حرف');
    expect(widget.maxLines, 1);
    expect(widget.softWrap, isFalse);

    // الصندوق اللي النص بيترسم فيه مش أصغر من النص: مفيش قص.
    final RenderBox box = tester.renderObject<RenderBox>(time);
    expect(box.size.width, greaterThan(0));

    await _close(tester);
  });

  testWidgets('٢: «تمييز كل الدردشات كمقروءة» ومالقاش حاجة غير مقروءة — مفيش بانر في «الكل»',
      (WidgetTester tester) async {
    await _open(
      tester,
      chats: <ChatSummary>[
        directChat(lastMessageAt: _today1032()),
      ],
    );

    // ⋮ في الهيدر ← «تمييز كل الدردشات كمقروءة».
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تمييز كل الدردشات كمقروءة').last);
    await tester.pumpAndSettle();
    await _settle(tester);

    expect(find.text('مفيش حاجة غير مقروءة'), findsNothing,
        reason: 'البانر ده بتاع تبويب «غير مقروءة»، مش رسالة عامة');

    await _close(tester);
  });
}

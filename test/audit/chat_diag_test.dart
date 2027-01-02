// تشخيص مفصّل للحالات اللي الأداة قالت عليها NO-EFFECT أو غامضة.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<FakeRepository> _open(WidgetTester tester, {List<ChatMessage>? msgs}) async {
  final c = directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[c],
    messages: <String, List<ChatMessage>>{
      c.id: msgs ??
          <ChatMessage>[
            ChatMessage(
              id: 'm1',
              chatId: c.id,
              seq: 1,
              senderId: 'friend',
              content: 'أهلاً بيك',
              type: 'text',
              createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
            ),
          ],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: repo, me: repo.me, chat: c),
  ));
  await _settle(tester);
  // مفيش `pumpAndSettle` هنا: رسالة صورة بتفضل عندها حركة (مؤشر تحميل)
  // فالشات ما بيسكنش، والانتظار الكامل بيـtimeout. `_settle` بتقدّم وقت
  // كفاية.
  return repo;
}

void _texts(String tag) {
  final out = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final d = (e.widget as Text).data;
    if (d != null && d.trim().isNotEmpty) out.add(d.trim());
  }
  // ignore: avoid_print
  print('DIAG|$tag|${out.join(' / ')}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('المايك: إيه اللي بيحصل فعلًا', (tester) async {
    final repo = await _open(tester);
    final mic = find.byIcon(Icons.mic_rounded);
    // ignore: avoid_print
    print('DIAG|mic-found|${mic.evaluate().length}');
    final btn = tester.widgetList<IconButton>(find.byType(IconButton)).where(
        (b) => (b.icon is Icon) && (b.icon as Icon).icon == Icons.mic_rounded);
    for (final b in btn) {
      // ignore: avoid_print
      print('DIAG|mic-iconbutton|onPressed=${b.onPressed != null}');
    }
    await tester.tap(mic.first, warnIfMissed: false);
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    _texts('mic-after');
    // ignore: avoid_print
    print('DIAG|mic-calls|${repo.calls.join(',')}');
    // ignore: avoid_print
    print('DIAG|mic-exception|${tester.takeException()}');
  });

  testWidgets('نسخ المحدد: الحافظة اتغيرت؟', (tester) async {
    String? clip;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clip = (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      },
    );
    final repo = await _open(tester);
    await tester.longPress(find.text('أهلاً بيك'));
    await _settle(tester);
    await tester.pumpAndSettle();
    // «تحديد رسايل» مش في شريط الأيقونات — هي في قايمة «⋮».
    await tapMessageMenuLabel(tester, 'تحديد رسايل');
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نسخ').first, warnIfMissed: false);
    await _settle(tester);
    // ignore: avoid_print
    print('DIAG|copy-clipboard|$clip');
    // ignore: avoid_print
    print('DIAG|copy-calls|${repo.calls.join(',')}');
    _texts('copy-after');
    // ignore: avoid_print
    print('DIAG|copy-exception|${tester.takeException()}');
  });

  testWidgets('زرار الكاميرا بيفتح إيه', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('كاميرا').first);
    await _settle(tester);
    await tester.pumpAndSettle();
    _texts('camera-after');
    // ignore: avoid_print
    print('DIAG|camera-sheets|${find.byType(BottomSheet).evaluate().length}');
  });

  testWidgets('الدوس على فقاعة صورة', (tester) async {
    final path = 'u/me/photo-1.png';
    await _open(tester, msgs: <ChatMessage>[
      ChatMessage(
        id: 'm1',
        chatId: 'chat-1',
        seq: 1,
        senderId: 'friend',
        content: path,
        type: 'file',
        createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
        metadata: <String, dynamic>{
          'path': path,
          'name': 'photo-1.png',
          'mime': 'image/png',
          'size': 2048,
        },
      ),
    ]);
    await tester.tap(find.text('photo-1.png'), warnIfMissed: false);
    await _settle(tester);
    // مش `pumpAndSettle`: عارض الصورة فيه حركة مستمرة فبيـtimeout.
    await tester.pump(const Duration(milliseconds: 400)); // design-lint: ok
    _texts('image-tap-after');
    // ignore: avoid_print
    print('DIAG|image-tap-route|${find.byType(Navigator).evaluate().length}');
  });

  testWidgets('الدوس على اسم الراسل/الفقاعة في جروب', (tester) async {
    final c = groupChat();
    final repo = FakeRepository(
      chats: <ChatSummary>[c],
      messages: <String, List<ChatMessage>>{
        c.id: <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: c.id,
            seq: 1,
            senderId: 'friend',
            content: 'كلام سارة',
            type: 'text',
            createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: c),
    ));
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('كلام سارة'), warnIfMissed: false);
    await _settle(tester);
    _texts('group-bubble-tap');
    // ignore: avoid_print
    print('DIAG|group-bubble-calls|${repo.calls.join(',')}');
  });
}

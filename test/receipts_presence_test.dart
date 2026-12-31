import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/profile_card.dart';
import 'package:messenger/data/presence_status.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'package:messenger/theme/palette_store.dart';

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

ChatMessage mine({required int seq, String content = 'رسالتي'}) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: 'me',
      content: content,
      createdAt: DateTime(2026, 12, 20, 10, 30),
    );

/// ألوان الشات بقت بتيجي من الباليت المختارة — نفس اللي `AppTheme.build`
/// بيسجّله في `ThemeExtension`، ومش من `AppChatColors.light/dark` القديمة
/// اللي كانت بتتحسب من بريست emerald ومبقى مفيش شاشة بتقرا منها.
AppChatColors chatColors() => PaletteStore.current.value.toChatColors();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('حالة الطرف التاني', () {
    final now = DateTime(2026, 12, 20, 12, 0);

    test('نبضة حديثة = متصل الآن', () {
      final status = presenceStatusOf(now.subtract(const Duration(seconds: 25)), now: now);
      expect(status.online, isTrue);
      expect(status.label, 'متصل الآن');
    });

    test('ساعة الجهاز ورا السيرفر بلحظات ما تبقاش "آخر ظهور"', () {
      final status = presenceStatusOf(now.add(const Duration(seconds: 5)), now: now);
      expect(status.online, isTrue);
    });

    test('بعد النافذة بيبقى آخر ظهور بالدقايق', () {
      // النافذة ٦ دقايق (النبضة كل ٥ + دقيقة سماحية) — شوف التعليق على
      // `presenceOnlineWindow`. التست كان بيسأل عن دقيقتين، وده جوّه النافذة.
      final PresenceStatus status = presenceStatusOf(
        now.subtract(presenceOnlineWindow + const Duration(seconds: 30)),
        now: now,
      );
      expect(status.online, isFalse, reason: 'بره نافذة الاتصال');
      expect(status.label, startsWith('آخر ظهور'));
      expect(
        presenceStatusOf(now.subtract(const Duration(minutes: 7)), now: now).label,
        'آخر ظهور قبل ٧ دقايق',
      );
      expect(
        presenceStatusOf(now.subtract(const Duration(minutes: 40)), now: now).label,
        'آخر ظهور قبل ٤٠ دقيقة',
      );
    });

    test('بالساعات وبالأيام', () {
      expect(
        presenceStatusOf(now.subtract(const Duration(hours: 3)), now: now).label,
        'آخر ظهور قبل ٣ ساعات',
      );
      expect(
        presenceStatusOf(now.subtract(const Duration(days: 1)), now: now).label,
        // الصياغة المعتمدة في الموجة: «أمس» مش «امبارح».
        'آخر ظهور أمس',
      );
    });

    test('مفيش معلومة = مفيش نص', () {
      final status = presenceStatusOf(null, now: now);
      expect(status.known, isFalse);
      expect(status.online, isFalse);
    });
  });

  testWidgets('فتح الشات فيه رسايل غير مقروءة بيسجل قراءة لآخر رسالة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1),
          message(id: 'm2', chatId: 'chat-1', seq: 2),
          message(id: 'm3', chatId: 'chat-1', seq: 3),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();
    // علامة القراءة بتتبعت بعد تجميع 600 مللي.
    await tester.pump(const Duration(milliseconds: 700));

    expect(repo.calls.any((c) => c == 'markRead:3'), isTrue);
  });

  testWidgets('الرسايل المخزّنة بتتسجل مقروءة عند الفتح من غير أي رسالة جديدة', (tester) async {
    final cached = <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1),
      message(id: 'm2', chatId: 'chat-1', seq: 2),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'msgs_v2_anon_chat-1':
          jsonEncode(cached.map((m) => m.toLocalJson()).toList()),
    });
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    )..emitOnWatch = false;

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));

    // مفيش أي حدث جاي من القناة — القراءة جاية من اللي ظاهر على الشاشة.
    expect(repo.calls.where((c) => c.startsWith('markRead')).toList(), contains('markRead:2'));
  });

  testWidgets('رسالتي: ✓ واحدة لحد التسليم، بعدها ✓✓ رمادي، وبعد القراءة ✓✓ أزرق',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [mine(seq: 1)]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    // العلامة بقت CustomPaint (TickMark) مش أيقونة: التست القديم كان بيدور
    // على Icons.done_all_rounded وده مابقاش موجود بعد إعادة تصميم الفقاعات.
    TickMark tick() => tester.widget<TickMark>(find.byType(TickMark));

    // لسه محدش قال إن جهاز الطرف التاني استلم: صح واحدة زي واتساب.
    expect(tick().count, 1);
    expect(tick().color, chatColors().statusSent);

    // جهاز الطرف التاني استلم الرسالة (سقف التسليم بقى ١).
    repo.deliveredCeiling = 1;
    // السؤال الدوري محروس بفجوة **ساعة حقيقية** (٥ ثواني): الزمن المزيّف في
    // التست بيحرّك المؤقت بس مش `DateTime.now()`. فبنعدّي ٦ ثواني حقيقية
    // الأول، وبعدها بنحرّك المؤقت دورة.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 6)));
    await tester.pump(const Duration(seconds: 21)); // دورة السؤال الدوري
    await tester.pumpAndSettle();
    expect(tick().count, 2);
    expect(tick().color, chatColors().statusDelivered);

    // الطرف التاني قرأ الرسالة
    repo.readCeiling = 1;
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 6)));
    await tester.pump(const Duration(seconds: 21)); // دورة السؤال الدوري
    await tester.pumpAndSettle();

    expect(tick().count, 2);
    expect(tick().color, chatColors().statusRead);
  });

  testWidgets('عنوان المحادثة الفردية بيقول متصل الآن', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    repo.lastSeen['friend'] = DateTime.now().subtract(const Duration(seconds: 20));

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('lastSeenOf:friend'));
    expect(find.text('متصل الآن'), findsOneWidget);
  });

  testWidgets('آخر ظهور قديم بيظهر بالنص، والبروفايل بيفتح من الاسم', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    // بره نافذة الاتصال (٦ دقايق) — ٥ كان جوّاها فبيطلع «متصل الآن».
    repo.lastSeen['friend'] =
        DateTime.now().subtract(const Duration(minutes: 7));
    // بطاقة البروفايل الحقيقية بتيجي من السيرفر؛ الـfake الافتراضي بيرجّع
    // 'friend' كيوزرنيم لأي حد مش أنا، وده مش عضو المحادثة ('sara').
    repo.profileCards['friend'] = ProfileCard(
      id: 'friend',
      username: 'sara',
      displayName: 'سارة',
      lastSeenAt: DateTime.now().subtract(const Duration(minutes: 7)),
    );

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    expect(find.text('آخر ظهور قبل ٧ دقايق'), findsOneWidget);

    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();

    expect(find.text('@sara'), findsOneWidget);
    // الهيدر بقى offstage بعد ما الصفحة اتعملها push، و`find` بيتخطاه —
    // فالسطر اللي بنشوفه هو بتاع صفحة المعلومات (نفس النص بعد ما الصفحة
    // بقت على presenceStatusOf).
    expect(find.text('آخر ظهور قبل ٧ دقايق'), findsOneWidget);
  });

  testWidgets('إشارة «بيكتب» بتوصل من قناة المحادثة نفسها', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    // نفس القناة اللي الرسايل جاية عليها: مفيش اشتراك تاني للكتابة.
    repo.typingController.add(<String, dynamic>{'user_id': 'friend'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('سارة بيكتب…'), findsOneWidget);
  });

  testWidgets('القناة السليمة: فحص الصحة مش بيعمل أي نداء', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('ensureChatChannel')), isFalse);
    expect(repo.calls, isNot(contains('loadNewer')));
  });

  testWidgets('القناة واقعة: فحص الصحة بيعيد الاشتراك', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    repo.channelSubscribed = false;
    repo.realtimeConnected = false;

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();
    expect(repo.calls.any((c) => c.startsWith('ensureChatChannel')), isFalse);

    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('ensureChatChannel:chat-1'));
    expect(repo.channelSubscribed, isTrue);
  });

  testWidgets('المجموعة مش بتسأل عن آخر ظهور', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': <ChatMessage>[]});
    await tester.pumpWidget(chatApp(repo, groupChat()));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('lastSeenOf')), isFalse);
    expect(find.text('عضوان'), findsOneWidget);
  });
}

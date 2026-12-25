import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_sync_state.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الرسائل المختفية: الإعداد، والاختفاء على الشاشة، والكاش المحلي.
///
/// اللي مش هنا: الحذف من التخزين. ده بيحصل في الداتابيز وB2 ومش بيتختبر من
/// التطبيق — إثباته في تقرير الشغل بصفوف حقيقية وlisting للبكت.

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('موديل الرسالة', () {
    test('expires_at بيتقرا ويتحسب صح', () {
      final at = DateTime.now().add(const Duration(hours: 1));
      final m = ChatMessage.fromMap(<String, dynamic>{
        'id': 'm1',
        'chat_id': 'c1',
        'seq': 1,
        'sender_id': 'u1',
        'content': 'أهلاً',
        'created_at': DateTime.now().toIso8601String(),
        'expires_at': at.toUtc().toIso8601String(),
      });
      expect(m.expiresAt, isNotNull);
      expect(m.isExpiredAt(DateTime.now()), isFalse);
      expect(m.isExpiredAt(DateTime.now().add(const Duration(hours: 2))), isTrue);
      expect(m.timeLeftAt(DateTime.now())!.inMinutes, inInclusiveRange(58, 60));
    });

    test('رسالة من غير expires_at مابتختفيش أبدًا', () {
      final m = ChatMessage.fromMap(<String, dynamic>{
        'id': 'm2',
        'chat_id': 'c1',
        'seq': 2,
        'sender_id': 'u1',
        'content': 'عادية',
        'created_at': DateTime.now().toIso8601String(),
      });
      expect(m.expiresAt, isNull);
      expect(m.isExpiredAt(DateTime.now().add(const Duration(days: 365))), isFalse);
      expect(m.timeLeftAt(DateTime.now()), isNull);
    });

    test('الكاش المحلي بيحفظ expires_at ويرجّعه', () {
      final at = DateTime(2026, 12, 22, 10, 30);
      final m = ChatMessage(
        id: 'm3',
        chatId: 'c1',
        seq: 3,
        senderId: 'u1',
        content: 'مؤقتة',
        createdAt: DateTime(2026, 12, 21, 10, 30),
        expiresAt: at,
      );
      final back = ChatMessage.fromMap(m.toLocalJson());
      expect(back.expiresAt, at);
    });
  });

  group('مخزن المحادثة', () {
    test('pruneExpired بيشيل المنتهي ويسيب الباقي والمؤشر مكانه', () {
      final now = DateTime(2026, 12, 21, 12);
      final state = MessageSyncState()
        ..seedInitial(<ChatMessage>[
          ChatMessage(
            id: 'a',
            chatId: 'c1',
            seq: 1,
            senderId: 'u',
            content: 'منتهية',
            createdAt: now.subtract(const Duration(hours: 25)),
            expiresAt: now.subtract(const Duration(minutes: 1)),
          ),
          ChatMessage(
            id: 'b',
            chatId: 'c1',
            seq: 2,
            senderId: 'u',
            content: 'لسه',
            createdAt: now,
            expiresAt: now.add(const Duration(hours: 23)),
          ),
          ChatMessage(
            id: 'c',
            chatId: 'c1',
            seq: 3,
            senderId: 'u',
            content: 'دائمة',
            createdAt: now,
          ),
        ]);

      expect(state.length, 3);
      expect(state.pruneExpired(now), isTrue);
      expect(state.length, 2);
      expect(state.at(1), isNull);
      expect(state.at(2), isNotNull);
      expect(state.at(3), isNotNull);
      // المؤشر ما بيرجعش لورا: الرسالة اللي اختفت مش هتتجاب تاني.
      expect(state.cursor, 3);
      // ومفيش حاجة اتشالت تاني.
      expect(state.pruneExpired(now), isFalse);
    });
  });

  group('إعداد المحادثة', () {
    test('chat_list بيوصل disappearing_seconds للموديل', () {
      final summary = ChatSummary.fromMap(<String, dynamic>{
        'id': 'c1',
        'type': 'direct',
        'title': '',
        'my_role': 'owner',
        'seq': 5,
        'members': <dynamic>[],
        'disappearing_seconds': 86400,
      });
      expect(summary.disappearingSeconds, 86400);
      expect(summary.disappearing, isTrue);
      expect(summary.toMap()['disappearing_seconds'], 86400);
    });
  });

  group('الشاشة', () {
    testWidgets('المحادثة المفعّلة بيبان فيها شريط واضح', (tester) async {
      final chat = directChat(disappearingSeconds: 86400);
      final repo = FakeRepository(chats: [chat]);
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      expect(find.text('الرسايل بتختفي بعد ٢٤ ساعة'), findsOneWidget);
    });

    testWidgets('المحادثة المقفولة مفيش فيها شريط', (tester) async {
      final chat = directChat();
      final repo = FakeRepository(chats: [chat]);
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      expect(find.textContaining('الرسايل بتختفي بعد'), findsNothing);
    });

    testWidgets('من الشريط: اختيار ٧ أيام بينادي الريبو ويحدّث الشريط',
        (tester) async {
      final chat = directChat(disappearingSeconds: 86400);
      final repo = FakeRepository(chats: [chat]);
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();

      expect(find.text('مقفولة'), findsOneWidget);
      await tester.tap(find.text('٧ أيام'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('setChatDisappearing:chat-1:604800'));
      expect(find.text('الرسايل بتختفي بعد ٧ أيام'), findsOneWidget);
    });

    testWidgets('من الشريط: اختيار ٩٠ يوم بيوصل للسيرفر ويظهر في الشريط',
        (tester) async {
      final chat = directChat(disappearingSeconds: 86400);
      final repo = FakeRepository(chats: [chat]);
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();

      expect(find.text('٩٠ يوم'), findsOneWidget);
      await tester.tap(find.text('٩٠ يوم'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('setChatDisappearing:chat-1:7776000'),
          reason: '٩٠ يوم = ٧٧٧٦٠٠٠ ثانية لازم توصل للريبو');
      expect(find.text('الرسايل بتختفي بعد ٩٠ يوم'), findsOneWidget);
    });

    testWidgets('أرقام الشيت من APK: عنوان ٢٠sp وخيارات ١٦sp', (tester) async {
      final chat = directChat(disappearingSeconds: 86400);
      final repo = FakeRepository(chats: [chat]);
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();

      // العنوان 20sp (dimen 0x7f070592) والخيارات 16sp (dimen 0x7f071381).
      final title = tester.widget<Text>(find.text('الرسايل المختفية'));
      expect(title.style?.fontSize, 20,
          reason: 'عنوان شيت الرسايل المختفية ٢٠sp زي APK');
      final option = tester.widget<Text>(find.text('٩٠ يوم'));
      expect(option.style?.fontSize, 16,
          reason: 'نص الخيار ١٦sp زي APK');
    });

    testWidgets('اختيار نفس القيمة الحالية مابيبعتش نداء', (tester) async {
      final chat = directChat(disappearingSeconds: 86400);
      final repo = FakeRepository(chats: [chat]);
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('٢٤ ساعة'));
      await tester.pumpAndSettle();

      expect(repo.calls.where((c) => c.startsWith('setChatDisappearing')), isEmpty);
    });

    testWidgets('رسالة عدّى وقتها مش بتترسم، واللي لسه وقتها بتترسم',
        (tester) async {
      final now = DateTime.now();
      final chat = directChat(disappearingSeconds: 86400);
      final repo = FakeRepository(
        chats: [chat],
        messages: {
          'chat-1': [
            message(
              id: 'old',
              chatId: 'chat-1',
              seq: 1,
              content: 'رسالة خلص وقتها',
              expiresAt: now.subtract(const Duration(minutes: 1)),
            ),
            message(
              id: 'live',
              chatId: 'chat-1',
              seq: 2,
              content: 'رسالة لسه موجودة',
              expiresAt: now.add(const Duration(hours: 5)),
            ),
          ],
        },
      );
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();

      expect(find.textContaining('رسالة خلص وقتها'), findsNothing);
      expect(find.textContaining('رسالة لسه موجودة'), findsOneWidget);
    });
  });
}

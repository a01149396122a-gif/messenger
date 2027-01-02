import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// علامات القراءة والقفل: شات مفتوح ورا شاشة القفل مينفعش يعلّم الرسايل
/// مقروءة، لأن صاحبها هيفتكر إن اللي قدام الجهاز شافها.

/// نفس سبب `lock_push_open_test`: شاشة القفل بترسم مؤشر مستمر، فـ
/// `pumpAndSettle` بيفضل يلف لحد مهلته (١٠ دقايق) ويقع بـTimeout.
Future<void> pumpFrames(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLockService lock = AppLockService.instance;

  Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: chat),
      );

  FakeRepository repoWithMessages() => FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1),
            message(id: 'm2', chatId: 'chat-1', seq: 2),
          ],
        },
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await lock.resetForTest();
    // الحساب الحقيقي (PBKDF2 في isolate) مش بيخلص جوه zone التست
    // (`_hashPinAsync` في app_lock_service.dart) — التست كان بيعلّق للأبد
    // وبيقتل الرن كله. بنحقن حساب رخيص حتمي، ومنطق القفل الحقيقي هو اللي
    // بيتقاس (نفس اللي app_lock_service_test.dart بيعمله).
    lock.hashOverride = (String pin, List<int> salt, int iterations) async =>
        <int>[...pin.codeUnits, ...salt];
    await lock.load();
  });

  testWidgets('والتطبيق مقفول: مفيش علامة قراءة بتتبعت', (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();

    final repo = repoWithMessages();
    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);
    await tester.pump(const Duration(milliseconds: 700));

    expect(repo.calls.any((c) => c.startsWith('markRead')), isFalse);
  });

  testWidgets('والتطبيق مفتوح: علامة القراءة بتتبعت زي الأول', (tester) async {
    final repo = repoWithMessages();
    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);
    await tester.pump(const Duration(milliseconds: 700));

    expect(repo.calls.any((c) => c.startsWith('markRead')), isTrue);
  });

  // نفس القاعدة على الإشعارات: المحادثة المفتوحة بتسكت الإشعار طول ما
  // المستخدم شايفها. والقفل معناه إنه مش شايفها — فالسكوت كان بيخلي
  // الرسالة توصل من غير أي تنبيه لحد ما يفتح التطبيق بنفسه.
  group('سكوت إشعار المحادثة المفتوحة', () {
    test('مفتوح على المحادثة: مفيش إشعار', () {
      expect(
        NotificationService.suppressForActiveChat(
          isActiveChat: true,
          locked: false,
        ),
        isTrue,
      );
    });

    test('مقفول على المحادثة: الإشعار بيوصل', () {
      expect(
        NotificationService.suppressForActiveChat(
          isActiveChat: true,
          locked: true,
        ),
        isFalse,
      );
    });

    test('محادثة تانية: الإشعار بيوصل في الحالتين', () {
      expect(
        NotificationService.suppressForActiveChat(
          isActiveChat: false,
          locked: false,
        ),
        isFalse,
      );
      expect(
        NotificationService.suppressForActiveChat(
          isActiveChat: false,
          locked: true,
        ),
        isFalse,
      );
    });
  });

  // القفل بيتبع الحساب اللي فعّله: جهاز اتسجّل عليه حساب تاني مينفعش يفضل
  // مقفول على رقم صاحب الحساب الأول.
  group('القفل والحساب', () {
    test('نفس الحساب: القفل بيفضل شغال', () async {
      await lock.bindAccount('user-a');
      await lock.enableWithPin('4821');
      await lock.resetForTestKeepPrefs();
      await lock.load();

      await lock.bindAccount('user-a');

      expect(lock.enabled.value, isTrue);
      expect(lock.hasPin, isTrue);
    });

    test('حساب تاني على نفس الجهاز: القفل بيتصفّر', () async {
      await lock.bindAccount('user-a');
      await lock.enableWithPin('4821');
      await lock.resetForTestKeepPrefs();
      await lock.load();
      expect(lock.enabled.value, isTrue);

      await lock.bindAccount('user-b');

      expect(lock.enabled.value, isFalse);
      expect(lock.hasPin, isFalse);
      expect(lock.isLocked, isFalse);
      expect(lock.biometricEnabled.value, isFalse);
    });

    test('قفل قديم من غير صاحب مسجّل: بيتبنّى الحساب الحالي', () async {
      await lock.enableWithPin('4821');
      await lock.resetForTestKeepPrefs();
      await lock.load();

      await lock.bindAccount('user-a');

      expect(lock.enabled.value, isTrue);
    });
  });
}

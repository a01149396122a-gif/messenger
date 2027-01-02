import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/push_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الإشعارات والقفل مع بعض: الدوس على إشعار والتطبيق مقفول لازم **ما**
/// يفتحش المحادثة (وبالتالي ما يبعتش علامة قراءة) قبل ما المستخدم يفتح القفل.

/// بديل `pumpAndSettle` في الملف ده.
///
/// **السبب مقيس:** شاشة القفل بترسم مؤشر تحميل مستمر، فـ`pumpAndSettle`
/// بيفضل يلف لحد مهلته (١٠ دقايق) وبعدين يرمي Timeout — وده اللي كان
/// مخلي `fast` ياخد ٢٧ دقيقة. البمبات محدودة بعدد، فبتقيس نفس السلوك
/// (الشاشة اللي ظهرت بعد كام فريم) من غير ما تستنى استقرار مش هيحصل.
Future<void> pumpFrames(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLockService lock = AppLockService.instance;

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

  Future<void> pumpList(WidgetTester tester, FakeRepository repo) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await pumpFrames(tester);
  }

  testWidgets('إشعار والتطبيق مقفول: المحادثة بتستنى لحد الفتح',
      (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    expect(lock.isLocked, isTrue);

    final chat = directChat();
    final repo = FakeRepository(chats: <dynamic>[chat].cast());
    await pumpList(tester, repo);

    PushService.instance.openChat(chat.id);
    await pumpFrames(tester);

    expect(find.byType(ChatScreen), findsNothing,
        reason: 'مينفعش تفتح محادثة ورا شاشة القفل');

    await lock.unlockWithPin('4821');
    await pumpFrames(tester);

    expect(find.byType(ChatScreen), findsOneWidget,
        reason: 'بعد فتح القفل المحادثة اللي جت من الإشعار تفتح');
  });

  testWidgets('من غير قفل: الإشعار بيفتح المحادثة على طول', (tester) async {
    final chat = directChat();
    final repo = FakeRepository(chats: <dynamic>[chat].cast());
    await pumpList(tester, repo);

    PushService.instance.openChat(chat.id);
    await pumpFrames(tester);

    expect(find.byType(ChatScreen), findsOneWidget);
  });
}

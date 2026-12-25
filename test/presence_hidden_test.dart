import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/presence_status.dart';
import 'package:messenger/data/privacy_presence_cache.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «آخر ظهور = محدش»: المسار الكامل، مش الإرسال بس.
///
/// السلسلة: `touch_last_seen` → `profiles.last_seen_at` → `chat_presence()`
/// (بيفلتر بـ`can_see_profile_field` من patch_119) → `lastSeenOf` في العميل →
/// `presenceStatusOf` → نص الهيدر.
///
/// السيرفر بيرجّع `null` لما الإعداد يمنع، والشاشة لازم ما تعرضش أي حاجة
/// ساعتها — لا «متصل الآن» ولا «آخر ظهور».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('قيمة مخفية (null من السيرفر) = مفيش معلومة، مش «متصل الآن»', () {
    final PresenceStatus hidden = presenceStatusOf(null);
    expect(hidden.known, isFalse);
    expect(hidden.label, isEmpty);
    expect(hidden.online, isFalse,
        reason: 'مفيش قيمة يعني مش أونلاين — مش العكس');
  });

  testWidgets('شات فردي والسيرفر مخبّي آخر ظهور: الهيدر مابيقولش أي حضور',
      (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ChatSummary chat = directChat();
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
    // السيرفر بيرجّع null لما صاحب الحساب مختار «محدش» (patch_119).
    repo.lastSeen.clear();

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await tester.pumpAndSettle();
    // نبضة الحضور الدورية بتحتاج وقت.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.textContaining('متصل الآن'), findsNothing);
    expect(find.textContaining('آخر ظهور'), findsNothing,
        reason: 'الإعداد مخبّي، فمفيش نص حضور خالص');
  });

  testWidgets('آخر ظهور ظاهر لما السيرفر يرجّع قيمة', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ChatSummary chat = directChat();
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
    repo.lastSeen['friend'] =
        DateTime.now().subtract(const Duration(minutes: 12));

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.textContaining('آخر ظهور'), findsWidgets,
        reason: 'لما القيمة متاحة، الشاشة بتعرضها');
  });

  test('قبل تحميل الخصوصية: الظهور مقفول (الاتجاه الآمن)', () {
    PrivacyPresenceCache.instance.reset();
    expect(AppSettingsStore.instance.presenceVisible.value, isFalse,
        reason: 'مش بنعلن حضورنا واحنا مش عارفين إعداد المستخدم');
  });

  test('التبادل: مخبّي آخر ظهوري = مش شايف آخر ظهور حد تاني', () {
    PrivacyPresenceCache.instance.reset();
    final DateTime tenMinutesAgo =
        DateTime.now().subtract(const Duration(minutes: 10));

    // قبل أي تحميل: زي الأول (السيرفر بيفلتر اللي مش من حقي).
    expect(presenceStatusOf(tenMinutesAgo).known, isTrue);

    // أنا مخبّي آخر ظهوري.
    PrivacyPresenceCache.instance.updateFrom(const PrivacySettings(
      lastSeen: PrivacyScope.nobody,
      profilePhoto: PrivacyScope.everyone,
      about: PrivacyScope.everyone,
      status: PrivacyScope.everyone,
      readReceipts: true,
      mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
    ));
    final PresenceStatus mine = presenceStatusOf(tenMinutesAgo);
    expect(mine.known, isFalse,
        reason: 'مش من حقي أشوف آخر ظهور غيري وأنا مخبّي بتاعي');
    expect(mine.online, isFalse);

    // ورجّعتها «الكل»: العرض بيرجع.
    PrivacyPresenceCache.instance.updateFrom(const PrivacySettings(
      lastSeen: PrivacyScope.everyone,
      profilePhoto: PrivacyScope.everyone,
      about: PrivacyScope.everyone,
      status: PrivacyScope.everyone,
      readReceipts: true,
      mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
    ));
    expect(presenceStatusOf(tenMinutesAgo).known, isTrue);
    PrivacyPresenceCache.instance.reset();
  });
}

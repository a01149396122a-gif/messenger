import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/settings/app_lock_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/update/update_settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الدفعة التانية من فحص الإعدادات والخصوصية: الحاجات اللي المستخدم
/// بيلمسها وبتعلق أو بتوعد بحاجة — الإشعارات، المظهر، التخزين، الخصوصية،
/// والإبلاغ عن مجموعة.
const AppUser me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

FakeRepository repoForQa() {
  final repo = FakeRepository(me: me);
  repo.privacy = const PrivacySettings(
    lastSeen: PrivacyScope.everyone,
    profilePhoto: PrivacyScope.contacts,
    about: PrivacyScope.everyone,
    status: PrivacyScope.contacts,
    readReceipts: true,
    mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
  );
  return repo;
}

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Widget screen(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, w) => Directionality(
        textDirection: TextDirection.rtl,
        child: w ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<void> pumpSettings(WidgetTester tester, FakeRepository repo,
    {double height = 1400}) async {
  tester.view.physicalSize = Size(412, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, w) => Directionality(
      textDirection: TextDirection.rtl,
      child: w ?? const SizedBox.shrink(),
    ),
    home: SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: me,
      onSignOut: () async {},
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الإبلاغ عن مجموعة من قائمتها بيبعت نوع chat', (tester) async {
    final chat = groupChat();
    final repo = FakeRepository(chats: [chat]);
    await tester.pumpWidget(chatApp(repo, chat));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    // القائمة أطول من الشاشة في التست (800×600)، والبند واقع تحت الحدود:
    // لازم نقرّبه الأول بدل ما الدوس يروح في الفراغ.
    // بند المحادثة اسمه «الإبلاغ» (`chat_screen.dart:12557`). «إبلاغ عن
    // المجموعة» موجود في معلومات المجموعة بس (`group_info_screen.dart:1496`)،
    // والتست بيدوّر عليه في قايمة المحادثة.
    await tester.ensureVisible(find.text('الإبلاغ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإبلاغ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سبب آخر'));
    await tester.pumpAndSettle();
    // «سبب آخر» بقى لازمه نص — الزرار مقفول على خانة فاضية.
    await tester.enterText(find.byType(TextField), 'محتوى مكرر');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إبلاغ'));
    await tester.pumpAndSettle();
    // حوار تأكيد قبل الإرسال (زي واتساب) — البلاغ مابيتشالش غير بعد «إبلاغ».
    expect(find.text('تبعت البلاغ؟'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('إبلاغ'),
    ));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('reportContent:chat:group-1:group-1:محتوى مكرر'));
  });

  testWidgets('«افتح إعدادات الإشعارات» مابيعلّقش لما قناة النظام مش موجودة',
      (tester) async {
    await tester.pumpWidget(screen(const NotificationsSettingsScreen()));
    await tester.pumpAndSettle();

    // صف «إشعارات النظام» هو اللي بيفتح إعدادات الجهاز (زرار
    // «افتح إعدادات الإشعارات» بيظهر بس لما الإذن يبقى مقفول).
    final Finder open = find.text('إشعارات النظام');
    // الشاشة بقت أطول (كارت «شكل كل نوع» فوقه)، والقايمة بتتبني بالجزء
    // الظاهر — فبنعمل سكرول لحد الصف بدل ما نفترض إنه مبني.
    await tester.scrollUntilVisible(open, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsSettingsScreen), findsOneWidget,
        reason: 'الشاشة لازم تفضل شغالة بعد الضغط');
  });

  testWidgets('المظهر: الوضع الفاتح بقى متاح ومالوش «سيتوفر قريبًا»',
      (tester) async {
    // الوضع الفاتح اتفكّ: `AppTheme.light()` جاهز، والخيار كان مقفول
    // بـ«سيتوفر قريبًا». التست كان لسه بيتحقق من القفل القديم.
    await tester.pumpWidget(screen(const AppearanceScreen()));
    await tester.pumpAndSettle();

    expect(find.text('سيتوفر قريبًا'), findsNothing,
        reason: '«سيتوفر قريبًا» لسه ظاهرة على خيار');
    // قرار المستخدم: الوضع الفاتح مؤجل. الخيار **مش موجود خالص** — لا
    // شغال ولا معطّل — لأن زرار مش شغال أسوأ من زرار مش موجود.
    expect(find.text('فاتح'), findsNothing,
        reason: 'خيار الوضع الفاتح ظهر من غير قرار');
    expect(find.text('داكن'), findsWidgets, reason: 'الوضع الداكن مش موجود');
    expect(find.text('حسب النظام'), findsWidgets,
        reason: 'خيار «حسب النظام» مش موجود');
  });

  testWidgets('التخزين: «امسح الكاش» بيسأل تأكيد والإلغاء مابيمسحش',
      (tester) async {
    final repo = repoForQa();
    // شاشة عالية: صف الكاش تحت الشاشة العادية، والـListView مابيبنيش
    // اللي برّه الشاشة.
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(screen(DataStorageScreen(repository: repo)));
    await tester.pumpAndSettle();

    final Finder clear = find.text('امسح');
    await tester.ensureVisible(clear);
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(find.text('تمسح الكاش؟'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.text('الكاش اتمسح'), findsNothing,
        reason: 'الإلغاء مابيمسحش');
  });

  testWidgets('الخصوصية: اختيار «انت بس» لآخر ظهور بيتحفظ', (tester) async {
    final repo = repoForQa();
    await tester.pumpWidget(screen(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('آخر ظهور'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انت بس').last);
    await tester.pumpAndSettle();

    expect(repo.privacy.lastSeen, PrivacyScope.nobody);
    expect(repo.calls, contains('savePrivacySettings'));
  });

  testWidgets('الاختفاء: القفل بيسيب كبوسة «قفلت مدة الرسائل المختفية»',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat(disappearingSeconds: 86400)],
    );
    await tester.pumpWidget(
        chatApp(repo, directChat(disappearingSeconds: 86400)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مقفولة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setChatDisappearing:chat-1:0'));
    expect(find.text('قفلت مدة الرسائل المختفية'), findsOneWidget);
    expect(find.textContaining('الرسايل بتختفي بعد'), findsNothing,
        reason: 'الشريط لازم يختفي بعد القفل');
  });

  testWidgets('الشات المحظور: الكتابة مقفولة ومفيش مربع إدخال', (tester) async {
    final repo = FakeRepository(chats: [directChat()]);
    repo.blocked.add('friend');
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    expect(find.textContaining('مش هتقدر تبعت رسالة'), findsOneWidget);
    expect(find.byType(TextField), findsNothing,
        reason: 'مفيش مربع كتابة في محادثة محظورة');
  });

  testWidgets('البحث بيلاقي «الكاش» ويفتح البيانات والتخزين', (tester) async {
    final repo = repoForQa();
    await pumpSettings(tester, repo);
    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'الكاش');
    await tester.pumpAndSettle();

    expect(find.text('البيانات والتخزين'), findsWidgets);
    await tester.tap(find.widgetWithText(SettingsTile, 'البيانات والتخزين'));
    await tester.pumpAndSettle();
    expect(find.byType(DataStorageScreen), findsOneWidget);
  });

  testWidgets('البحث بيلاقي «قفل» ويفتح قفل التطبيق', (tester) async {
    final repo = repoForQa();
    await pumpSettings(tester, repo);
    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'قفل');
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(SettingsTile, 'قفل التطبيق'));
    await tester.pumpAndSettle();
    expect(find.byType(AppLockSettingsScreen), findsOneWidget);
  });

  testWidgets('«تحديثات التطبيق» بيفتح شاشة الإعدادات ومابيعلّقش', (tester) async {
    final repo = repoForQa();
    await pumpSettings(tester, repo, height: 2400);
    final Finder update = find.text('تحديثات التطبيق');
    await tester.ensureVisible(update);
    await tester.pumpAndSettle();
    await tester.tap(update);
    await tester.pumpAndSettle();

    // الصف بيفتح «إعدادات تحديث التطبيق» — الفحص بقى جوّاها.
    expect(find.byType(UpdateSettingsScreen), findsOneWidget);
    expect(find.text('تحديث رسايل تلقائيًا'), findsOneWidget);
    expect(find.text('تحديث رسايل متوفر'), findsOneWidget);

    // والفحص من جوه الشاشة ما بيعلّقش.
    final Finder check = find.text('التحقق من التحديثات');
    await tester.ensureVisible(check);
    await tester.tap(check);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateSettingsScreen), findsOneWidget);
  });
}

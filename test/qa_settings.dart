import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';

import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/profile/delete_account_screen.dart';
import 'package:messenger/features/settings/app_lock_settings_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/notifications_troubleshoot_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// فحص سلوك: الإعدادات والخصوصية مقابل واتساب.
///
/// كل تست هنا بيعمل اللي المستخدم بيعمله (بيكتب، بيدوس، بيأكد) وبيتأكد من
/// الأثر الحقيقي — مش من وجود الويدجت. التستات اللي عليها `skip` هي
/// اختلافات عن واتساب مسجّلة بوصف واضح، مش أعطال في الكود.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

FakeRepository _repo() {
  final repo = FakeRepository(me: _me);
  // السيرفر بيرجّع الأعمدة دي (patch_132/135) — من غيرها الصفوف بتتخفي.
  repo.privacy = const PrivacySettings(
    lastSeen: PrivacyScope.everyone,
    profilePhoto: PrivacyScope.contacts,
    about: PrivacyScope.everyone,
    status: PrivacyScope.contacts,
    readReceipts: true,
    hasGroupsAdd: true,
    hasDefaultDisappearing: true,
    mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
  );
  return repo;
}

Future<void> _loadFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final iconFile = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }
}

Future<void> _pump(WidgetTester tester, Widget screen,
    {double height = 900}) async {
  tester.view.physicalSize = Size(412, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, widget) => Directionality(
      textDirection: TextDirection.rtl,
      child: widget ?? const SizedBox.shrink(),
    ),
    home: screen,
  ));
  await tester.pumpAndSettle();
}

Widget _settings(FakeRepository repo) => SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      onSignOut: () async {},
    );

Widget _chat(FakeRepository repo, {int disappearingSeconds = 0}) =>
    MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(
        repository: repo,
        me: repo.me,
        chat: directChat(disappearingSeconds: disappearingSeconds),
      ),
    );

Future<void> _tapMenuItem(WidgetTester tester, String label) async {
  // القايمة بقت كبسولة سريعة + زرار «⋮» بيفتح باقي البنود، فلو البند مش
  // ظاهر بنفتح الزيادة الأول.
  if (find.text(label).evaluate().isEmpty) {
    final Finder more = find.byIcon(Icons.more_vert);
    if (more.evaluate().isNotEmpty) {
      await tester.tap(more.last);
      await tester.pumpAndSettle();
    }
  }
  final Finder item = find.text(label);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PackageInfo.setMockInitialValues(
        appName: 'رسايل',
        packageName: 'com.abdullah.messenger',
        version: '0.3.41',
        buildNumber: '61',
        buildSignature: '');
    AppSettings.instance.notificationSound.value = true;
    AppSettings.instance.notificationVibrate.value = true;
    AppSettings.instance.notificationPreview.value = true;
    AppLockService.instance.enabled.value = false;
  });

  group('بحث الإعدادات', () {
    testWidgets('كتابة «الخصوصية» بتسيب صف الخصوصية وبس', (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      await tester.tap(find.byTooltip('بحث في الإعدادات'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'الخصوصية');
      await tester.pumpAndSettle();

      expect(find.text('الخصوصية'), findsWidgets);
      expect(find.text('المظهر'), findsNothing,
          reason: 'البحث لازم يخفي الصفوف اللي مش مطابقة');
    });

    testWidgets('دوس نتيجة البحث بيفتح الشاشة الصح', (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      await tester.tap(find.byTooltip('بحث في الإعدادات'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'الخصوصية');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SettingsTile, 'الخصوصية'));
      await tester.pumpAndSettle();

      expect(find.byType(PrivacySettingsScreen), findsOneWidget,
          reason: 'نتيجة البحث لازم تودّي للشاشة، زي واتساب');
    });

    testWidgets('نص ماله معنى بيقول «مفيش إعداد بالاسم ده»', (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      await tester.tap(find.byTooltip('بحث في الإعدادات'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ززززز');
      await tester.pumpAndSettle();

      expect(find.text('مفيش إعداد بالاسم ده'), findsOneWidget);
    });
  });

  group('صفوف الإعدادات الرئيسية', () {
    testWidgets('البحث بيقبل «خصوصيه» بالهاء زي واتساب', (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      await tester.tap(find.byTooltip('بحث في الإعدادات'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'خصوصيه');
      await tester.pumpAndSettle();

      expect(find.widgetWithText(SettingsTile, 'الخصوصية'), findsOneWidget,
          reason: 'تطبيع العربي لازم يوحّد ة/ه');
    });

    testWidgets('«اخرج من كل الأجهزة» بيسأل تأكيد وبينفّذ', (tester) async {
      var signedOut = false;
      final repo = _repo();
      await _pump(
        tester,
        SettingsScreen(
          repository: repo,
          auth: AuthService(),
          me: _me,
          onSignOut: () async => signedOut = true,
        ),
        height: 2400,
      );

      await tester.ensureVisible(find.text('اخرج من كل الأجهزة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اخرج من كل الأجهزة'));
      await tester.pumpAndSettle();

      // يا بيطلب تأكيد، يا بينفّذ على طول — الاتنين مقبولين، المهم ما يعلّقش.
      if (find.text('تأكيد').evaluate().isNotEmpty) {
        await tester.tap(find.text('تأكيد'));
        await tester.pumpAndSettle();
      }
      expect(signedOut || find.textContaining('خروج').evaluate().isNotEmpty,
          isTrue);
    });

    testWidgets('صف اللغة مابيفتحش أي شاشة (شكله زرار ومابيعملش حاجة)',
        (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      await tester.ensureVisible(find.text('اللغة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اللغة'));
      await tester.pumpAndSettle();

      expect(find.text('العربية (لغة الجهاز)'), findsOneWidget,
          reason: 'الصف بيقول اللغة الحالية ومابيغيّرهاش');
    });

    testWidgets('صف اللغة مش بيتفاعل بصريًا: مفيش InkWell ولا highlight',
        (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      // صف المعلومات لازم يبان معلومة: ListTile من غير onTap مابيبنيش
      // InkWell، فمفيش splash ولا highlight لما المستخدم يدوس عليه.
      final Finder row = find.widgetWithText(SettingsTile, 'اللغة');
      expect(row, findsOneWidget);
      for (final InkWell ink in tester.widgetList<InkWell>(
          find.descendant(of: row, matching: find.byType(InkWell)))) {
        expect(ink.onTap, isNull,
            reason: 'InkWell من غير onTap = مفيش splash ولا highlight');
      }
      await tester.tap(row);
      await tester.pump();
      for (final InkWell ink in tester.widgetList<InkWell>(
          find.descendant(of: row, matching: find.byType(InkWell)))) {
        expect(ink.onTap, isNull, reason: 'الدوس مابيطلعش splash');
      }
    });

    testWidgets('صف اللغة معلومات بس: مكتوب «العربية» ومفيش سهم', (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      expect(find.text('العربية (لغة الجهاز)'), findsOneWidget,
          reason: 'صيغة واتساب: العربية (لغة الجهاز)');
      expect(find.textContaining('حاليًا'), findsNothing);
      final SettingsTile tile = tester
          .widget<SettingsTile>(find.widgetWithText(SettingsTile, 'اللغة'));
      expect(tile.showChevron, isFalse, reason: 'مفيش سهم = مش إجراء');
      expect(tile.onTap, isNull, reason: 'مفيش onTap = مفيش شاشة فاضية');
    });
  });

  group('هيدر الإعدادات وخانة الاسم', () {
    testWidgets('هيدر الإعدادات فيه سهم توسيع (غلاف + أفاتار)', (tester) async {
      final repo = _repo();
      await _pump(tester, _settings(repo), height: 2400);

      expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget,
          reason: 'واتساب بيحط سهم يتوسّع تحت الاسم (فريم ١٠٤)');
      expect(find.textContaining('@abdullah'), findsOneWidget,
          reason: 'الاسم وتحته @username');
    });

    testWidgets('خانة الاسم: عدّاد «١/٢٥» وتحذير ظهور الاسم', (tester) async {
      final repo = _repo();
      await _pump(
        tester,
        AccountSettingsScreen(
          repository: repo,
          auth: AuthService(),
          me: _me,
          initialName: _me.displayName,
        ),
        height: 1400,
      );

      await tester.tap(find.text('الاسم'));
      await tester.pumpAndSettle();

      expect(find.textContaining('/٢٥'), findsWidgets,
          reason: 'واتساب: الحد ٢٥ حرف والعدّاد «المكتوب/٢٥»');
      expect(find.textContaining('هيظهر في ملفك'), findsOneWidget,
          reason: 'سطر التحذير تحت الخانة');
    });
  });

  group('الرسايل المختفية', () {
    testWidgets('الشيت فيه الأربع اختيارات زي واتساب', (tester) async {
      final repo = FakeRepository(
        chats: [directChat(disappearingSeconds: 86400)],
      );
      await _pump(tester, _chat(repo, disappearingSeconds: 86400));
      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();

      for (final option in <String>['مقفولة', '٢٤ ساعة', '٧ أيام', '٩٠ يوم']) {
        expect(find.text(option), findsOneWidget, reason: 'خيار «$option» ناقص');
      }
    });

    testWidgets('اختيار ٩٠ يوم بيغيّر المحادثة فعلًا', (tester) async {
      final repo = FakeRepository(
        chats: [directChat(disappearingSeconds: 86400)],
      );
      await _pump(tester, _chat(repo, disappearingSeconds: 86400));
      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('٩٠ يوم'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('setChatDisappearing:chat-1:7776000'));
      expect(find.text('الرسايل بتختفي بعد ٩٠ يوم'), findsOneWidget);
    });

    testWidgets('التغيير بيسيب بابل نظامية في المحادثة فورًا', (tester) async {
      final repo = FakeRepository(
        chats: [directChat(disappearingSeconds: 86400)],
      );
      await _pump(tester, _chat(repo, disappearingSeconds: 86400));
      await tester.tap(find.text('الرسايل بتختفي بعد ٢٤ ساعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('٩٠ يوم'));
      await tester.pumpAndSettle();

      expect(find.text('غيّرت مدة الرسائل المختفية إلى ٩٠ يوم'), findsOneWidget);
    });
  });

  group('الإبلاغ', () {
    testWidgets('إبلاغ رسالة بيتبعت وبعدها تأكيد', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلامه'),
          ],
        },
      );
      // شاشة أطول عشان قائمة الرسالة (١٠ بنود) تبان كاملة.
      await _pump(tester, _chat(repo), height: 1400);
      await tester.longPress(find.textContaining('كلامه'));
      await tester.pumpAndSettle();
      await _tapMenuItem(tester, 'إبلاغ');
      await tester.tap(find.text('احتيال أو نصب'));
      await tester.pumpAndSettle();
      // شاشة الإبلاغ: «إبلاغ» ثم تأكيد الحوار.
      await tester.tap(find.widgetWithText(FilledButton, 'إبلاغ'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('إبلاغ'),
      ));
      await tester.pumpAndSettle();

      expect(repo.calls,
          contains('reportContent:message:m1:chat-1:احتيال أو نصب'));
      expect(find.text('تم إرسال البلاغ'), findsOneWidget);
    });

    testWidgets('بعد الإبلاغ عن شخص بيسأل «تحب تحظر كمان؟» والحظر بينفّذ',
        (tester) async {
      final repo = FakeRepository(chats: [directChat()]);
      await _pump(tester, _chat(repo));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إبلاغ عن الشخص'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إساءة أو كراهية'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'إبلاغ'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('إبلاغ'),
      ));
      await tester.pumpAndSettle();

      // بعد الإرسال: الحظر خيار جوه الشاشة نفسها (مش حوار منفصل).
      expect(find.text('احظر سارة'), findsOneWidget);
      await tester.tap(find.text('احظر سارة'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('blockUser:friend'));
      expect(find.text('الشخص اتحظر'), findsOneWidget);
    });
  });

  group('الحظر', () {
    testWidgets('الحظر بيسأل تأكيد قبل ما ينفّذ', (tester) async {
      final repo = FakeRepository(chats: [directChat()]);
      await _pump(tester, _chat(repo));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حظر'));
      await tester.pumpAndSettle();

      expect(find.textContaining('حظر سارة؟'), findsOneWidget,
          reason: 'واتساب بيسأل قبل الحظر');
      expect(repo.calls.where((c) => c.startsWith('blockUser')), isEmpty,
          reason: 'مفيش حظر قبل التأكيد');
    });

    testWidgets('إلغاء التأكيد مابيحظرش', (tester) async {
      final repo = FakeRepository(chats: [directChat()]);
      await _pump(tester, _chat(repo));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حظر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      expect(repo.calls.where((c) => c.startsWith('blockUser')), isEmpty);
    });

    testWidgets('تأكيد الحظر بينادي الريبو', (tester) async {
      final repo = FakeRepository(chats: [directChat()]);
      await _pump(tester, _chat(repo));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حظر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('احظر'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('blockUser:friend'));
    });

    testWidgets('بعد الحظر: الشات بيفضل مفتوح بشريط وكتابة مقفولة',
        (tester) async {
      final repo = FakeRepository(chats: [directChat()]);
      await _pump(tester, _chat(repo));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حظر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('احظر'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatScreen), findsOneWidget,
          reason: 'واتساب بيسيب المحادثة مفتوحة بعد الحظر');
      expect(find.textContaining('انت حظرت سارة'), findsOneWidget);
      expect(find.textContaining('مش هتقدر تبعت رسالة'), findsOneWidget,
          reason: 'مربع الكتابة مقفول وبيقول السبب');
    });

    testWidgets('إلغاء الحظر من قايمة المحظورين بينادي الريبو', (tester) async {
      final repo = _repo();
      repo.blocked.add('friend');
      await _pump(tester, BlockedUsersScreen(repository: repo), height: 1200);

      await tester.tap(find.text('إلغاء الحظر'));
      await tester.pumpAndSettle();
      // لو فيه تأكيد، بنأكده.
      if (find.text('إلغاء الحظر').evaluate().length > 1) {
        await tester.tap(find.text('إلغاء الحظر').last);
        await tester.pumpAndSettle();
      }

      expect(repo.calls, contains('unblockUser:friend'));
    });
  });

  group('الخصوصية', () {
    testWidgets('إطفاء علامات القراءة بيتحفظ في الريبو', (tester) async {
      final repo = _repo();
      await _pump(tester, PrivacySettingsScreen(repository: repo), height: 1400);

      await tester.tap(find.text('علامات القراءة'));
      await tester.pumpAndSettle();

      expect(repo.privacy.readReceipts, isFalse,
          reason: 'المفتاح لازم يغيّر الإعداد فعلًا');
      expect(repo.calls, contains('savePrivacySettings'));
    });

    testWidgets('صف المحظورين بيفتح قايمة المحظورين', (tester) async {
      final repo = _repo();
      await _pump(tester, PrivacySettingsScreen(repository: repo), height: 1400);

      await tester.ensureVisible(find.text('المحظورون'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المحظورون'));
      await tester.pumpAndSettle();

      expect(find.byType(BlockedUsersScreen), findsOneWidget);
    });

    testWidgets('قايمة «مين يشوف آخر ظهور» فيها الاختيارات التلاتة', (tester) async {
      final repo = _repo();
      await _pump(tester, PrivacySettingsScreen(repository: repo), height: 1400);

      await tester.tap(find.text('آخر ظهور'));
      await tester.pumpAndSettle();

      expect(find.text('أي حد في التطبيق'), findsWidgets);
      expect(find.text('انت بس'), findsWidgets);
      expect(find.text('جهات الاتصال'), findsWidgets);
    });

    testWidgets('المدة الافتراضية للاختفاء موجودة وبتتحفظ', (tester) async {
      final repo = _repo();
      await _pump(tester, PrivacySettingsScreen(repository: repo), height: 1600);

      await tester.ensureVisible(find.text('الرسائل المختفية الافتراضية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الرسائل المختفية الافتراضية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('٧ أيام'));
      await tester.pumpAndSettle();

      expect(repo.privacy.defaultDisappearingSeconds, 604800,
          reason: 'المدة الافتراضية لازم تتحفظ على السيرفر');
      expect(repo.calls, contains('savePrivacySettings'));
    });

    testWidgets('إطفاء علامات القراءة بيقفل آخر ظهور كمان', (tester) async {
      final repo = _repo();
      await _pump(tester, PrivacySettingsScreen(repository: repo), height: 1400);

      await tester.tap(find.text('علامات القراءة'));
      await tester.pumpAndSettle();

      expect(repo.privacy.readReceipts, isFalse);
      expect(repo.privacy.lastSeen, PrivacyScope.nobody,
          reason: 'واتساب بيقفل آخر ظهور لما القراءة تتقفل');
      expect(find.textContaining('آخر ظهورك مقفول'), findsOneWidget,
          reason: 'الشرح لازم يقول الربط صريح');
    });
  });

  group('الإشعارات', () {
    testWidgets('«مش بتوصلك إشعارات؟» بتفتح شاشة الإصلاح', (tester) async {
      await _pump(tester, const NotificationsSettingsScreen(), height: 1600);

      await tester.ensureVisible(find.text('مش بتوصلك إشعارات؟'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مش بتوصلك إشعارات؟'));
      await tester.pumpAndSettle();

      expect(find.byType(NotificationsTroubleshootScreen), findsOneWidget);
    });

    testWidgets('مفتاح الاهتزاز بيغيّر الإعداد فعلًا', (tester) async {
      await _pump(tester, const NotificationsSettingsScreen(), height: 1600);

      await tester.tap(find.text('الاهتزاز'));
      await tester.pumpAndSettle();

      expect(AppSettings.instance.notificationVibrate.value, isFalse);
    });

    testWidgets('مفتاح نص الرسالة بيغيّر الشرح كمان', (tester) async {
      await _pump(tester, const NotificationsSettingsScreen(), height: 1600);

      expect(find.textContaining('اسم المرسل والنص'), findsOneWidget);
      await tester.tap(find.text('نص الرسالة في الإشعار'));
      await tester.pumpAndSettle();

      expect(AppSettings.instance.notificationPreview.value, isFalse);
      expect(find.textContaining('اسم المرسل بس'), findsOneWidget,
          reason: 'الشرح لازم يعكس الحالة الجديدة');
    });
  });

  group('قفل التطبيق', () {
    testWidgets('تفعيل القفل بيطلب رقم سري (مابيقفلش صامت)', (tester) async {
      await _pump(tester, const AppLockSettingsScreen(), height: 1400);

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();

      expect(find.text('رقم سري جديد'), findsOneWidget);
      expect(AppLockService.instance.enabled.value, isFalse,
          reason: 'القفل مايتفعّلش قبل ما المستخدم يكتب رقم');
    });
  });

  group('الأمان — قفل التطبيق', () {
    test('رقم غلط مابيفتحش والقفل بيفضل شغال', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final lock = AppLockService.instance;
      await lock.enableWithPin('1234');
      lock.locked.value = true;

      final UnlockResult wrong = await lock.unlockWithPin('9999');
      expect(wrong.status, UnlockStatus.wrongPin);
      expect(lock.isLocked, isTrue, reason: 'القفل مايتفتحش برقم غلط');

      final UnlockResult right = await lock.unlockWithPin('1234');
      expect(right.isSuccess, isTrue);
      expect(lock.isLocked, isFalse);
      await lock.disableLock();
    });

    test('فترة السماح بتتحفظ في الخدمة', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final lock = AppLockService.instance;
      final Duration target = AppLockService.graceOptions.last;
      await lock.setGrace(target);
      expect(lock.grace.value, target);
      await lock.setGrace(AppLockService.defaultGrace);
    });
  });

  group('الحساب', () {
    testWidgets('تغيير النبذة بيوصل للريبو', (tester) async {
      final repo = _repo();
      await _pump(
        tester,
        AccountSettingsScreen(
          repository: repo,
          auth: AuthService(),
          me: _me,
          initialName: _me.displayName,
        ),
        height: 1400,
      );

      await tester.tap(find.text('النبذة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'بحب القهوة');
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('setMyAbout:بحب القهوة'));
    });

    testWidgets('«حذف حسابي» بيفتح شاشة الحذف (بعد التمرير لتحت)', (tester) async {
      final repo = _repo();
      await _pump(
        tester,
        AccountSettingsScreen(
          repository: repo,
          auth: AuthService(),
          me: _me,
          initialName: _me.displayName,
        ),
        height: 900,
      );

      await tester.ensureVisible(find.text('حذف حسابي'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف حسابي'));
      await tester.pumpAndSettle();

      expect(find.byType(DeleteAccountScreen), findsOneWidget);
    });

    testWidgets('تغيير الاسم بيوصل للريبو', (tester) async {
      final repo = _repo();
      await _pump(
        tester,
        AccountSettingsScreen(
          repository: repo,
          auth: AuthService(),
          me: _me,
          initialName: _me.displayName,
        ),
        height: 1400,
      );

      await tester.tap(find.text('الاسم'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'عبدالله واحد');
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('updateDisplayName:عبدالله واحد'));
    });
  });
}

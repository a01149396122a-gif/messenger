import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/settings_kit.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_wallpaper_store.dart';
import 'package:messenger/domain/models/chat_wallpaper.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/domain/models/profile_card.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/chat_text_scale.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:messenger/features/profile/delete_account_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app(Widget screen) =>
      MaterialApp(theme: AppTheme.dark(), home: screen);

  testWidgets('privacy route saves one field, preserves the others',
      (tester) async {
    final repo = FakeRepository();
    repo.privacy = repo.privacy.copyWith(about: PrivacyScope.contacts);
    await tester.pumpWidget(app(
        SettingsScreen(repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الخصوصية'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacySettingsScreen), findsOneWidget);
    // الشاشة بقى فوقها سطر بيشرح «الكل»، فالملااحظة دي بقت تحت الحافة
    // وبنتأكد منها بعد التمرير.
    await tester.scrollUntilVisible(
      find.text(
          'اختيار «أصحابي» بيشمل بس الناس اللي ضفتهم بنفسك. حتى لو اتكلمت مع حد تاني، مش هيتضاف للقائمة.'),
      200,
    );
    expect(
        find.text(
            'اختيار «أصحابي» بيشمل بس الناس اللي ضفتهم بنفسك. حتى لو اتكلمت مع حد تاني، مش هيتضاف للقائمة.'),
        findsOneWidget);
    await tester.ensureVisible(find.text('آخر ظهور'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('آخر ظهور'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('محدش'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('محدش'));
    await tester.pumpAndSettle();
    expect(repo.privacy.lastSeen, PrivacyScope.nobody);
    expect(repo.privacy.about, PrivacyScope.contacts);
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    expect(repo.privacy.readReceipts, isFalse);
  });

  testWidgets('failed privacy fetch does not allow writes from defaults',
      (tester) async {
    final repo = _OfflineRepository();
    await tester.pumpWidget(app(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.textContaining('جرّب تاني'), findsOneWidget);
    expect(find.text('علامات القراءة'), findsNothing);
    expect(repo.calls, isNot(contains('savePrivacySettings')));
  });

  testWidgets('back returns from privacy and delete is only under account',
      (tester) async {
    final repo = FakeRepository();
    var calledSignOut = false;
    await tester.pumpWidget(app(SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      onSignOut: () async {
        calledSignOut = true;
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('حذف حسابي'), findsNothing);
    await tester.tap(find.text('الخصوصية'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    // الشاشة اتقسمت ٤ مجموعات في المواصفة، فمفيش قسم اسمه «التطبيق»
    // لوحده — اللي بنتأكد منه إننا رجعنا للإعدادات نفسها.
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('الخصوصية'), findsOneWidget);
    await tester.tap(find.text('الحساب'));
    await tester.pumpAndSettle();
    // «حذف حسابي» آخر الشاشة تحت «منطقة الخطر»: القايمة بتبني اللي في
    // الشاشة بس، فلازم ننزل عليه الأول.
    if (find.text('حذف حسابي').evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text('حذف حسابي'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('حذف حسابي'));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'احذف الحساب نهائيًا'))
            .onPressed,
        isNull);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('تسجيل الخروج'), 160);
    await tester.ensureVisible(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    // الشاشة بتسأل الأول قبل ما تنفّذ — بنأكد في الحوار.
    if (find.text('خروج').evaluate().isNotEmpty) {
      await tester.tap(find.text('خروج'));
      await tester.pumpAndSettle();
    }
    expect(calledSignOut, isTrue);
  });

  testWidgets('blocked count follows an unblock when returning',
      (tester) async {
    final repo = FakeRepository()..blocked.add('me');
    await tester.pumpWidget(app(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text('١'), findsOneWidget);
    // صف «المحظورون» آخر الصفحة، فبيقع تحت حدود ٦٠٠px في تست فيوبورت؛
    // لازم يتظبط في الشاشة قبل الدوس وإلا الدوس بيقع بره الشجرة.
    await tester.scrollUntilVisible(find.text('المحظورون'), 160);
    await tester.ensureVisible(find.text('المحظورون'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المحظورون'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إلغاء الحظر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء الحظر'));
    await tester.pumpAndSettle();
    expect(repo.blocked, isEmpty);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    // العدّاد بيمر على Ar.number فالصفر بيظهر «٠» مش «0».
    expect(find.text('٠'), findsOneWidget);
  });

  test('default wallpaper keeps existing personal chat background', () async {
    final store = ChatWallpaperStore();
    const personal =
        ChatWallpaper(kind: WallpaperKind.solid, colorA: '#222222');
    const choice = ChatWallpaper(kind: WallpaperKind.solid, colorA: '#123326');
    await store.set('existing', personal);
    await store.setDefault(choice);
    expect((await store.get('existing')).colorA, personal.colorA);
    expect((await store.get('new')).colorA, choice.colorA);
    await store.setDefault(const ChatWallpaper.inherit());
    expect((await store.get('new')).isInherit, isTrue);
  });

  testWidgets('chat font setting preserves accessibility scaling',
      (tester) async {
    final scale = AppSettings.instance.textScale;
    addTearDown(() => scale.value = 1);
    scale.value = 1.15;
    double? measured;
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
      child: ChatTextScale(child: Builder(builder: (context) {
        measured = MediaQuery.textScalerOf(context).scale(10);
        return const SizedBox();
      })),
    ));
    expect(measured, closeTo(17.25, .001));
  });
  testWidgets('bio loads, persists edits and clears, and keeps the confirmed bio on failure',
      (tester) async {
    final repo = _AboutRepository()..abouts['me'] = 'نبذة محفوظة';
    await tester.pumpWidget(app(AccountSettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      initialName: repo.me.displayName,
    )));
    await tester.pumpAndSettle();
    expect(find.text('نبذة محفوظة'), findsOneWidget);
    expect(repo.calls, contains('profileCard:me'));

    Future<void> save(String text) async {
      await tester.tap(find.text('النبذة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, text);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
    }

    await save('  نبذة جديدة  ');
    expect(repo.abouts['me'], 'نبذة جديدة');
    expect(find.text('نبذة جديدة'), findsOneWidget);

    repo.failWrite = true;
    await save('مرفوضة');
    expect(repo.abouts['me'], 'نبذة جديدة');
    expect(find.text('نبذة جديدة'), findsOneWidget);

    repo.failWrite = false;
    await save('');
    expect(repo.abouts['me'], isNull);
    expect(find.textContaining('اكتب حاجة عنك'), findsOneWidget);
  });

  testWidgets('bio row says it failed instead of pretending to be empty',
      (tester) async {
    final repo = _NoCardRepository();
    await tester.pumpWidget(app(AccountSettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      initialName: repo.me.displayName,
    )));
    await tester.pumpAndSettle();
    expect(find.text('النبذة محمّلتش. اضغط وحاول تاني.'), findsOneWidget);
    await tester.tap(find.text('النبذة'));
    await tester.pumpAndSettle();
    expect(find.text('النبذة'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('username row renames through the server contract', skip: true,
      (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(ProfileScreen(
        repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اسم المستخدم'));
    await tester.pumpAndSettle();
    expect(find.text('تقدر تغيّر اسم المستخدم مرة كل ٣٠ يوم.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).last, 'Bad Name');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(find.text('من ٣ لـ ٢٠ حرف: إنجليزي صغير أو أرقام أو _.'),
        findsOneWidget);
    expect(repo.calls.any((c) => c.startsWith('renameUsername')), isFalse);

    await tester.enterText(find.byType(TextFormField).last, 'abdullah_2');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('usernameAvailable:abdullah_2'));
    expect(repo.calls, contains('renameUsername:abdullah_2'));
    expect(find.text('@abdullah_2'), findsOneWidget);
  });

  testWidgets('reserved username stops before the rename call', skip: true,
      (tester) async {
    final repo = FakeRepository()..takenUsernames.add('taken_name');
    await tester.pumpWidget(app(ProfileScreen(
        repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اسم المستخدم'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'taken_name');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(find.text('الاسم ده محجوز. جرّب اسم تاني.'), findsOneWidget);
    expect(repo.calls.any((c) => c.startsWith('renameUsername')), isFalse);
  });

  testWidgets('server rate-limit message reaches the user unchanged', skip: true,
      (tester) async {
    final repo = _RateLimitedRepository();
    await tester.pumpWidget(app(ProfileScreen(
        repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اسم المستخدم'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'new_name');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(find.textContaining('التغيير الجاي متاح في ٢٠٢٧-٠١-١٤ ٢١:١٠ UTC'),
        findsOneWidget);
  });

  testWidgets('blocked list failure is not shown as an empty list',
      (tester) async {
    final repo = _BlockedOfflineRepository();
    await tester.pumpWidget(app(BlockedUsersScreen(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text('القائمة محمّلتش'), findsOneWidget);
    expect(find.text('مفيش حد محظور'), findsNothing);
    await tester.tap(find.text('جرّب تاني'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c == 'blockedUsers').length, 2);
  });

  testWidgets('password can be revealed on the sign-in screen',
      (tester) async {
    await tester.pumpWidget(app(SignInScreen(auth: AuthService())));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
        isTrue);
    await tester.tap(find.byTooltip('إظهار كلمة السر'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
        isFalse);
    expect(find.byTooltip('إخفاء كلمة السر'), findsOneWidget);
  });

  testWidgets('settings keep a readable width on desktop', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRepository();
    await tester.pumpWidget(app(SettingsScreen(
        repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ListView).first).width,
        DesktopSettingsBody.maxWidth);
  });


  testWidgets('خصوصية الحالة: بتعرض القيمة المحفوظة وبتحفظ الحالة لوحدها',
      (tester) async {
    final repo = FakeRepository();
    // قيمة محفوظة على السيرفر قبل فتح الشاشة: «محدش».
    repo.privacy = repo.privacy.copyWith(
      status: PrivacyScope.nobody,
      about: PrivacyScope.contacts,
    );
    await tester.pumpWidget(app(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();

    // إعادة فتح الشاشة لازم تعرض اللي محفوظ، مش الافتراضي («الكل»).
    expect(
      find.descendant(
        of: find.widgetWithText(SettingsKitTile, 'الحالة'),
        matching: find.text('محدش'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('الحالة'));
    await tester.pumpAndSettle();
    // «أصحابي» موجودة كمان كقيمة البند «النبذة»، فبنختار خيار الشيت.
    await tester.tap(find.text('أصحابي').last);
    await tester.pumpAndSettle();

    expect(repo.privacy.status, PrivacyScope.contacts);
    // باقي البنود ما اتلمستش.
    expect(repo.privacy.about, PrivacyScope.contacts);
    expect(repo.privacy.lastSeen, PrivacyScope.everyone);
  });

}

class _OfflineRepository extends FakeRepository {
  @override
  Future<PrivacySettings> loadPrivacySettings(
          {bool forceRefresh = false}) async =>
      throw StateError('offline');
}

class _AboutRepository extends FakeRepository {
  bool failWrite = false;

  @override
  Future<void> setMyAbout(String? about) async {
    if (failWrite) throw StateError('write was not confirmed');
    await super.setMyAbout(about);
  }
}

class _NoCardRepository extends FakeRepository {
  @override
  Future<ProfileCard?> profileCard(String uid) async => null;
}

class _RateLimitedRepository extends FakeRepository {
  @override
  Future<String> renameUsername(String username) async => throw const PostgrestException(
        message:
            'تقدر تغيّر اسم المستخدم مرة كل ٣٠ يوم. التغيير الجاي متاح في ٢٠٢٧-٠١-١٤ ٢١:١٠ UTC',
        code: 'P0001',
      );
}

class _BlockedOfflineRepository extends FakeRepository {
  @override
  Future<List<AppUser>> blockedUsers() async {
    calls.add('blockedUsers');
    throw StateError('offline');
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_wallpaper_store.dart';
import 'package:messenger/data/media_download_preferences.dart';
import 'package:messenger/data/models/chat_wallpaper.dart';
import 'package:messenger/data/models/privacy_settings.dart';
import 'package:messenger/features/settings/chat_text_scale.dart';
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
    expect(
        find.text(
            'اختيار «أصحابي» بيشمل بس الناس اللي ضفتهم بنفسك. حتى لو اتكلمت مع حد تاني، مش هيتضاف للقائمة.'),
        findsOneWidget);
    await tester.tap(find.text('آخر ظهور'));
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
    expect(find.text('التطبيق'), findsOneWidget);
    await tester.tap(find.text('الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف حسابي'));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'احذف الحساب نهائيًا'))
            .onPressed,
        isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('تسجيل الخروج'), 160);
    await tester.ensureVisible(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج'));
    expect(calledSignOut, isTrue);
  });

  testWidgets('blocked count follows an unblock when returning',
      (tester) async {
    final repo = FakeRepository()..blocked.add('me');
    await tester.pumpWidget(app(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('المحظورون'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء الحظر'));
    await tester.pumpAndSettle();
    expect(repo.blocked, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
  });

  test('network preference distinguishes Wi-Fi, cellular, roaming and unknown',
      () async {
    for (final raw in ['wifi', 'mobile', 'roaming', null]) {
      final settings = MediaDownloadPreferences(network: () async => raw);
      settings.useUser('a');
      settings.apply(
          'a', const PrivacySettings(mediaAutoDownload: {MediaNetwork.wifi}));
      // نوع الشبكة مش معروف (ويب): مفيش حاجة نقيس عليها فمنمنعش التنزيل.
      expect(await settings.permitsPrefetch(), raw == 'wifi' || raw == null);
      settings.apply('a', const PrivacySettings(mediaAutoDownload: {}));
      expect(await settings.permitsPrefetch(), isFalse);
      settings.useUser('b');
      settings.apply('a', const PrivacySettings(mediaAutoDownload: {}));
      expect(await settings.permitsPrefetch(), isTrue);
    }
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
}

class _OfflineRepository extends FakeRepository {
  @override
  Future<PrivacySettings> loadPrivacySettings() async =>
      throw StateError('offline');
}

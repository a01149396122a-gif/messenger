import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/owner_console_repository.dart';
import 'package:messenger/features/admin/owner_console_screen.dart';
import 'package:messenger/features/admin/remote_config_payload.dart';
import 'package:messenger/features/admin/wcag_contrast.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/owner_console_tokens.dart';

/// صف `app_remote_config` الافتراضي زي ما patch_128 بيكتبه.
Map<String, dynamic> _defaultPayload() => <String, dynamic>{
  'maintenance': <String, dynamic>{
    'enabled': false,
    'message_ar': 'صيانة سريعة.',
  },
  'version_gate': <String, dynamic>{
    'min_build': 180,
    'latest_build': 185,
    'update_url': '',
    'message_ar': 'إصدار جديد.',
  },
  'branding': <String, dynamic>{
    'app_title': 'رسايل',
    'developer_name': 'الإمبراطور',
    'support_whatsapp': '+201120269070',
    'accent_hex': '#00E5FF',
    'gold_hex': '#FFC857',
    'hero_banner_url': '',
    'hero_banner_version': 1,
    'chat_wallpaper_url': '',
    'chat_wallpaper_version': 1,
    'splash_overlay_url': '',
    'splash_overlay_version': 1,
    'launcher_icon_alias': 'default',
  },
  'limits': <String, dynamic>{
    'max_voice_seconds': 600,
    'max_media_mb': 25,
    'edit_window_seconds': 900,
    'delete_everyone_seconds': 3600,
    'story_ttl_hours': 24,
    'max_forward_chats': 5,
    'notif_banner_ms': 4500,
    'max_reaction_emojis': <String>['❤️', '🔥'],
  },
  'flags': <String, dynamic>{
    'voice_lock_enabled': true,
    'stories_enabled': true,
    'calls_enabled': true,
    'stickers_enabled': true,
    'dynamic_notif_enabled': true,
    'inline_quick_reply': true,
    'registration_open': true,
  },
  'rollouts': <String, dynamic>{
    'new_voice_ecg': 100,
    'experimental_theme_skin': 0,
  },
  'future_section': <String, dynamic>{'keep_me': true},
};

RemoteConfigInput _input({
  int minBuild = 180,
  int latestBuild = 185,
  String accentHex = '#00E5FF',
  String goldHex = '#FFC857',
  String updateUrl = '',
  String heroBannerUrl = '',
  AnnouncementInput announcement = AnnouncementInput.empty,
  Map<String, int>? rollouts,
}) {
  return RemoteConfigInput(
    maintenanceEnabled: false,
    maintenanceMessageAr: 'صيانة سريعة.',
    minBuild: minBuild,
    latestBuild: latestBuild,
    updateUrl: updateUrl,
    updateMessageAr: 'إصدار جديد.',
    appTitle: 'رسايل',
    developerName: 'الإمبراطور',
    supportWhatsapp: '+201120269070',
    accentHex: accentHex,
    goldHex: goldHex,
    heroBannerUrl: heroBannerUrl,
    chatWallpaperUrl: '',
    splashOverlayUrl: '',
    maxVoiceSeconds: 600,
    maxMediaMb: 25,
    editWindowSeconds: 900,
    deleteEveryoneSeconds: 3600,
    flags: const <String, bool>{'stories_enabled': false},
    rollouts: rollouts ?? const <String, int>{'new_voice_ecg': 40},
    announcement: announcement,
  );
}

class _FakeRepository implements OwnerConsoleRepository {
  _FakeRepository({required this.owner, this.payload});

  final bool owner;
  Map<String, dynamic>? payload;
  int saveCalls = 0;
  int logCalls = 0;
  Map<String, dynamic>? lastSaved;

  RemoteConfigSnapshot get _snapshot => RemoteConfigSnapshot(
    version: 3,
    payload: payload ?? _defaultPayload(),
  );

  @override
  Future<bool> verifyIsOwner() async => owner;

  @override
  Future<RemoteConfigSnapshot> loadRemoteConfig() async => _snapshot;

  @override
  Future<RemoteConfigSnapshot> saveRemoteConfigPayload(
    Map<String, dynamic> newPayload,
  ) async {
    saveCalls++;
    lastSaved = newPayload;
    payload = newPayload;
    return RemoteConfigSnapshot(version: 4, payload: newPayload);
  }

  @override
  Future<List<ClientErrorLogEntry>> recentErrorLogs({required int limit}) async {
    logCalls++;
    return <ClientErrorLogEntry>[
      ClientErrorLogEntry(
        id: 'row-1',
        appBuild: 191,
        deviceModel: 'Infinix X683',
        osVersion: 'Android 13',
        screenName: 'chat_screen',
        errorMessage: 'RenderFlex overflowed by 12 pixels',
        createdAt: DateTime(2026, 12, 22, 9, 30),
      ),
    ];
  }
}

void main() {
  group('فحص التباين', () {
    test('السيان الافتراضي بيعدي 4.5 على خلفية OLED', () {
      final Color cyan = parseHexColor('#00E5FF')!;
      expect(contrastOnOled(cyan), greaterThanOrEqualTo(4.5));
    });

    test('رمادي غامق بيفشل الفحص', () {
      final Color dark = parseHexColor('#202020')!;
      expect(contrastOnOled(dark), lessThan(4.5));
    });

    test('التحويل بين #RRGGBB وColor مقفول', () {
      expect(hexFromColor(parseHexColor('#18d2a6')!), '#18D2A6');
      expect(parseHexColor('#12345'), isNull);
      expect(parseHexColor('18D2A6'), isNull);
    });
  });

  group('فحص الإدخال', () {
    test('min_build أكبر من latest_build بيمنع الحفظ', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(minBuild: 200, latestBuild: 185),
      );
      expect(check.canSave, isFalse);
      expect(check.blockers.single, contains('أكبر من'));
    });

    test('أكسنت تباينه ضعيف بيترفض ويرجع للسيان مع ذكر النسبة', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(accentHex: '#202020'),
      );
      expect(check.canSave, isTrue);
      expect(check.input.accentHex, OwnerConsoleTokens.fallbackAccentHex);
      expect(check.notices.single, contains(':١'));
      expect(check.notices.single, contains('#202020'));
    });

    test('أكسنت مش #RRGGBB بيمنع الحفظ', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(accentHex: 'cyan'),
      );
      expect(check.canSave, isFalse);
    });

    test('ذهبي تباينه ضعيف بيمنع الحفظ (من غير تبديل)', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(goldHex: '#1A1A1A'),
      );
      expect(check.canSave, isFalse);
      expect(check.blockers.single, contains('#1A1A1A'));
    });

    test('رابط مش https بيمنع الحفظ', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(updateUrl: 'http://example.com/app.apk'),
      );
      expect(check.canSave, isFalse);
    });

    test('إعلان شغّال من غير عنوان بيمنع الحفظ', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(
          announcement: AnnouncementInput(
            enabled: true,
            titleAr: '',
            bodyAr: 'نص',
            imageUrl: '',
            actionLabelAr: '',
            actionDeepLink: '',
            startsAt: null,
            endsAt: null,
            dismissible: true,
          ),
        ),
      );
      expect(check.canSave, isFalse);
    });

    test('نهاية الإعلان قبل بدايته بتمنع الحفظ', () {
      final RemoteConfigCheck check = checkRemoteConfigInput(
        _input(
          announcement: AnnouncementInput(
            enabled: true,
            titleAr: 'عنوان',
            bodyAr: 'نص',
            imageUrl: '',
            actionLabelAr: '',
            actionDeepLink: '',
            startsAt: DateTime(2026, 12, 25, 10),
            endsAt: DateTime(2026, 12, 24, 10),
            dismissible: true,
          ),
        ),
      );
      expect(check.canSave, isFalse);
      expect(check.blockers.single, contains('قبل بدايته'));
    });
  });

  group('بناء الـpayload', () {
    test('بيحافظ على أي مفتاح مش بنحرره', () {
      final Map<String, dynamic> payload = buildRemoteConfigPayload(
        base: _defaultPayload(),
        input: _input(),
      );
      expect(payload['future_section'], <String, dynamic>{'keep_me': true});
      expect(
        (payload['branding'] as Map<String, dynamic>)['launcher_icon_alias'],
        'default',
      );
      expect(
        (payload['limits'] as Map<String, dynamic>)['story_ttl_hours'],
        24,
      );
      // مفيش config_version: السيرفر بيزوّده بنفسه.
      expect(payload.containsKey('config_version'), isFalse);
    });

    test('رقم نسخة الصورة بيزيد لوحده لما الرابط يتغيّر وبس', () {
      final Map<String, dynamic> changed = buildRemoteConfigPayload(
        base: _defaultPayload(),
        input: _input(heroBannerUrl: 'https://cdn.example.com/hero.png'),
      );
      final Map<String, dynamic> branding =
          changed['branding'] as Map<String, dynamic>;
      expect(branding['hero_banner_version'], 2);
      expect(branding['chat_wallpaper_version'], 1);
      expect(branding['splash_overlay_version'], 1);

      final Map<String, dynamic> same = buildRemoteConfigPayload(
        base: changed,
        input: _input(heroBannerUrl: 'https://cdn.example.com/hero.png'),
      );
      expect(
        (same['branding'] as Map<String, dynamic>)['hero_banner_version'],
        2,
      );
    });

    test('نسبة الإطلاق بتتحفظ رقم صحيح بين 0 و100', () {
      final Map<String, dynamic> payload = buildRemoteConfigPayload(
        base: _defaultPayload(),
        input: _input(
          rollouts: <String, int>{'new_voice_ecg': 250, 'x': -3},
        ),
      );
      final Map<String, dynamic> rollouts =
          payload['rollouts'] as Map<String, dynamic>;
      expect(rollouts['new_voice_ecg'], 100);
      expect(rollouts['x'], 0);
      expect(rollouts['new_voice_ecg'], isA<int>());
    });

    test('الإعلان بيتحفظ جوه payload.announcement بتوقيت UTC', () {
      final Map<String, dynamic> payload = buildRemoteConfigPayload(
        base: _defaultPayload(),
        input: _input(
          announcement: AnnouncementInput(
            enabled: true,
            titleAr: 'تحديث',
            bodyAr: 'نص الإعلان',
            imageUrl: '',
            actionLabelAr: 'افتح',
            actionDeepLink: '/chats',
            startsAt: DateTime.utc(2026, 12, 24, 8),
            endsAt: DateTime.utc(2026, 12, 31, 8),
            dismissible: true,
          ),
        ),
      );
      final Map<String, dynamic> announcement =
          payload['announcement'] as Map<String, dynamic>;
      expect(announcement['enabled'], isTrue);
      expect(announcement['starts_at'], '2026-12-24T08:00:00.000Z');
      expect(announcement['ends_at'], '2026-12-31T08:00:00.000Z');
    });
  });

  group('الشاشة', () {
    Future<void> pumpConsole(
      WidgetTester tester,
      _FakeRepository repository,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: OwnerConsoleScreen(repository: repository),
        ),
      );
      // مفيش pumpAndSettle: مؤشر التحميل بيلف للأبد.
      await tester.pump();
      await tester.pump();
    }

    testWidgets('لو is_app_owner رجعت false مفيش أي إعدادات', (tester) async {
      await pumpConsole(tester, _FakeRepository(owner: false));

      expect(find.text('الصفحة دي للمالك بس'), findsOneWidget);
      expect(find.text('حفظ'), findsNothing);
      expect(find.text('التحكم'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
    });

    testWidgets('المالك بيشوف التابات والحقول', (tester) async {
      await pumpConsole(tester, _FakeRepository(owner: true));

      expect(find.text('التحكم'), findsOneWidget);
      expect(find.text('الهوية'), findsOneWidget);
      expect(find.text('الإطلاق'), findsOneWidget);
      expect(find.text('الأعطال'), findsOneWidget);
      expect(find.text('حفظ'), findsOneWidget);
    });

    testWidgets('min_build أكبر من latest_build بيمنع أي كتابة', (tester) async {
      final _FakeRepository repository = _FakeRepository(owner: true);
      await pumpConsole(tester, repository);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'أقل إصدار مسموح'),
        '200',
      );
      await tester.pump();

      await tester.tap(find.text('حفظ'));
      await tester.pump();
      await tester.pump();

      expect(repository.saveCalls, 0);
      expect(find.textContaining('أكبر من'), findsWidgets);
    });

    testWidgets('الحفظ السليم بيبعت payload من غير config_version', (tester) async {
      final _FakeRepository repository = _FakeRepository(owner: true);
      await pumpConsole(tester, repository);

      await tester.tap(find.text('حفظ'));
      await tester.pump();
      await tester.pump();

      expect(repository.saveCalls, 1);
      expect(repository.lastSaved!.containsKey('config_version'), isFalse);
      expect(repository.lastSaved!['future_section'], isNotNull);
    });

    testWidgets('أكسنت ضعيف: الشارة بتقول النسبة والتبديل بالسيان', (tester) async {
      final _FakeRepository repository = _FakeRepository(owner: true);
      await pumpConsole(tester, repository);

      await tester.tap(find.text('الهوية'));
      // حركة تبديل التاب لازم تخلص قبل ما الحقول تتبني.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.enterText(
        find.widgetWithText(TextFormField, 'لون الأكسنت \u2066#RRGGBB\u2069'),
        '#202020',
      );
      await tester.pump();

      expect(find.textContaining('تباين الأكسنت'), findsWidgets);
      expect(find.textContaining('هيترفض'), findsOneWidget);
    });
  });
}

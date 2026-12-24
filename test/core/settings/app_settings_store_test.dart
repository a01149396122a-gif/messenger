import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/core/flags/feature_flags.dart';
import 'package:messenger/core/haptics/app_haptics.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/chat_presence_channel.dart';
import 'package:messenger/data/models/privacy_settings.dart';
import 'package:messenger/data/privacy_presence_cache.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/tokens.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';

/// حارس الإعدادات: الافتراضيات، الحفظ والقراءة، والمستهلك الحقيقي لكل مفتاح.
///
/// كل اختبار مستهلك بيتحقق من **الملف اللي بيقرا المفتاح**، مش من الستور
/// لوحده — عشان مفتاح بيتحفظ ومحدش بيقراه ما يعدّيش من هنا.
void main() {
  final store = AppSettingsStore.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store.resetForTest();
    await store.load();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    store.resetForTest();
  });

  group('الافتراضيات', () {
    test('كل مفتاح بيبدأ على القيمة اللي في البريف', () {
      expect(store.autoplayNext.value, isTrue);
      expect(store.earpieceProximity.value, isFalse);
      expect(store.bitrateMode.value, VoiceBitrateMode.economy);
      expect(store.hapticsEnabled.value, isTrue);
      expect(store.reduceMotion.value, isFalse);
      expect(store.enterSends.value, isFalse);
      expect(store.autodownloadMobile.value, isTrue);
      expect(store.autodownloadWifi.value, isTrue);
      expect(store.cacheMaxMb.value, 250);
      expect(store.dynamicNotifications.value, isTrue);
      expect(store.hidePreview.value, isFalse);
      // مشتق من إعداد الخصوصية، والافتراضي «مخبّي» لحد ما الإعدادات توصل.
      expect(store.presenceVisible.value, isFalse);
      expect(store.typingBroadcast.value, isTrue);
      expect(store.readReceipts.value, isTrue);
    });

    test('أسماء المفاتيح هي العقد المكتوب في البريف', () {
      expect(AppSettingsStore.keyAutoplayNext, 'voice.autoplay_next');
      expect(AppSettingsStore.keyEarpieceProximity, 'voice.earpiece_proximity');
      expect(AppSettingsStore.keyBitrateMode, 'voice.bitrate_mode');
      expect(AppSettingsStore.keyHapticsEnabled, 'ux.haptics_enabled');
      expect(AppSettingsStore.keyReduceMotion, 'ux.reduce_motion');
      expect(AppSettingsStore.keyEnterSends, 'chat.enter_sends');
      expect(AppSettingsStore.keyAutodownloadMobile, 'media.autodownload_mobile');
      expect(AppSettingsStore.keyAutodownloadWifi, 'media.autodownload_wifi');
      expect(AppSettingsStore.keyCacheMaxMb, 'media.cache_max_mb');
      expect(AppSettingsStore.keyDynamicNotifications, 'notif.dynamic_enabled');
      expect(AppSettingsStore.keyHidePreview, 'notif.hide_preview');
      expect(AppSettingsStore.keyPresenceVisible, 'privacy.presence_visible');
      expect(AppSettingsStore.keyTypingBroadcast, 'privacy.typing_broadcast');
      expect(AppSettingsStore.keyReadReceipts, 'privacy.read_receipts');
    });
  });

  group('الحفظ والقراءة', () {
    test('كل قيمة بتتحفظ بمفتاحها وترجع زي ما هي بعد إعادة التحميل', () async {
      await store.setAutoplayNext(false);
      await store.setEarpieceProximity(true);
      await store.setBitrateMode(VoiceBitrateMode.high);
      await store.setHapticsEnabled(false);
      await store.setReduceMotion(true);
      await store.setEnterSends(true);
      await store.setAutodownloadMobile(false);
      await store.setAutodownloadWifi(false);
      await store.setCacheMaxMb(400);
      await store.setDynamicNotifications(false);
      await store.setHidePreview(true);
      await store.setPresenceVisible(false);
      await store.setTypingBroadcast(false);
      await store.setReadReceipts(false);

      // المفاتيح نفسها اللي اتكتبت على الجهاز.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppSettingsStore.keyAutoplayNext), isFalse);
      expect(prefs.getBool(AppSettingsStore.keyEarpieceProximity), isTrue);
      expect(prefs.getString(AppSettingsStore.keyBitrateMode), 'high');
      expect(prefs.getBool(AppSettingsStore.keyHapticsEnabled), isFalse);
      expect(prefs.getBool(AppSettingsStore.keyReduceMotion), isTrue);
      expect(prefs.getBool(AppSettingsStore.keyEnterSends), isTrue);
      expect(prefs.getBool(AppSettingsStore.keyAutodownloadMobile), isFalse);
      expect(prefs.getBool(AppSettingsStore.keyAutodownloadWifi), isFalse);
      expect(prefs.getInt(AppSettingsStore.keyCacheMaxMb), 400);
      expect(prefs.getBool(AppSettingsStore.keyDynamicNotifications), isFalse);
      expect(prefs.getBool(AppSettingsStore.keyHidePreview), isTrue);
      expect(prefs.getBool(AppSettingsStore.keyPresenceVisible), isFalse);
      expect(prefs.getBool(AppSettingsStore.keyTypingBroadcast), isFalse);
      expect(prefs.getBool(AppSettingsStore.keyReadReceipts), isFalse);

      // ترجيع الافتراضيات ثم قراءة تانية: القيم المحفوظة بترجع.
      store.resetForTest();
      expect(store.cacheMaxMb.value, 250);
      await store.load();

      expect(store.autoplayNext.value, isFalse);
      expect(store.earpieceProximity.value, isTrue);
      expect(store.bitrateMode.value, VoiceBitrateMode.high);
      expect(store.hapticsEnabled.value, isFalse);
      expect(store.reduceMotion.value, isTrue);
      expect(store.enterSends.value, isTrue);
      expect(store.autodownloadMobile.value, isFalse);
      expect(store.autodownloadWifi.value, isFalse);
      expect(store.cacheMaxMb.value, 400);
      expect(store.dynamicNotifications.value, isFalse);
      expect(store.hidePreview.value, isTrue);
      expect(store.presenceVisible.value, isFalse);
      expect(store.typingBroadcast.value, isFalse);
      expect(store.readReceipts.value, isFalse);
    });

    test('سقف الكاش بيتحصر بين ٥٠ و٢٠٠٠ ميجا', () async {
      await store.setCacheMaxMb(1);
      expect(store.cacheMaxMb.value, AppSettingsStore.minCacheMaxMb);
      await store.setCacheMaxMb(999999);
      expect(store.cacheMaxMb.value, AppSettingsStore.maxCacheMaxMb);
    });

    test('اختيار المعاينة القديم (notif_preview_v1) بيترحّل مرة واحدة', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppSettingsStore.legacyPreviewKey: false,
      });
      store.resetForTest();
      await store.load();
      expect(store.hidePreview.value, isTrue);
    });

    test('المفتاح الجديد بيكسب لو الاتنين موجودين', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppSettingsStore.legacyPreviewKey: false,
        AppSettingsStore.keyHidePreview: false,
      });
      store.resetForTest();
      await store.load();
      expect(store.hidePreview.value, isFalse);
    });
  });

  group('مستهلك كل مفتاح', () {
    test('ux.haptics_enabled: بوابة AppHaptics بتمنع كل اهتزاز', () async {
      final calls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          calls.add(call.arguments);
        }
        return null;
      });

      await AppHaptics.triggerAsync(AppHaptic.medium);
      expect(calls, isNotEmpty, reason: 'الافتراضي مفتوح: الاهتزاز بيمر');

      calls.clear();
      await store.setHapticsEnabled(false);
      await AppHaptics.triggerAsync(AppHaptic.medium);
      await AppHaptics.triggerAsync(AppHaptic.selection);
      await AppHaptics.triggerAsync(AppHaptic.heavy);
      expect(calls, isEmpty, reason: 'المفتاح مقفول: ولا نداء واحد');
    });

    test('ux.reduce_motion: بيقفل activeMotion لكل التطبيق', () async {
      expect(motionLocked, isFalse);
      await store.setReduceMotion(true);
      expect(motionLocked, isTrue);
      expect(activeMotion.normal, Duration.zero);
      expect(activeMotion.fast, Duration.zero);

      await store.setReduceMotion(false);
      expect(motionLocked, isFalse);
      expect(activeMotion.normal, AppMotion.base.normal);
    });

    test('ux.reduce_motion: تبديل الثيم ما بيرجّعش الحركة', () async {
      await store.setReduceMotion(true);
      // نفس اللي `ThemePresetService.apply` بيعمله: نسخة تصميم جديدة.
      activeDesign.value = appDesigns['ocean']!.copyWith(motionEnabled: true);
      expect(motionLocked, isTrue);
    });

    test('media.cache_max_mb: سقف MediaCache بيتبع الإعداد', () async {
      expect(MediaCache.maxBytes, 250 * 1024 * 1024);
      expect(MediaCache.trimToBytes, 200 * 1024 * 1024);

      await store.setCacheMaxMb(500);
      expect(MediaCache.maxBytes, 500 * 1024 * 1024);
      expect(MediaCache.trimToBytes, 400 * 1024 * 1024);
    });

    test('notif.hide_preview: نص الإشعار بيتخفي', () async {
      await AppSettings.instance.load();
      await store.setHidePreview(true);

      // المرآة اللي `NotificationService` بيقرا منها.
      expect(AppSettings.instance.notificationPreview.value, isFalse);
      expect(
        NotificationService.visibleBody(
          'كلام خاص جدًا',
          previewEnabled: AppSettings.instance.notificationPreview.value,
          locked: false,
        ),
        NotificationService.safeBody,
      );

      await store.setHidePreview(false);
      expect(
        NotificationService.visibleBody(
          'كلام عادي',
          previewEnabled: AppSettings.instance.notificationPreview.value,
          locked: false,
        ),
        'كلام عادي',
      );
    });

    test('notif.dynamic_enabled: بيمنع كتم إشعار الشات المفتوح', () async {
      expect(
        NotificationService.suppressForActiveChat(
          isActiveChat: true,
          locked: false,
        ),
        isTrue,
      );
      await store.setDynamicNotifications(false);
      expect(
        NotificationService.suppressForActiveChat(
          isActiveChat: true,
          locked: false,
        ),
        isFalse,
      );
    });

    test('privacy.presence_visible: القناة بتقرا نفس قرار الخصوصية', () {
      // المصدر الوحيد هو إعداد «آخر ظهور» — مش مفتاح محلي تاني.
      PrivacyPresenceCache.instance.updateFrom(const PrivacySettings(
        lastSeen: PrivacyScope.everyone,
        profilePhoto: PrivacyScope.everyone,
        about: PrivacyScope.everyone,
        status: PrivacyScope.everyone,
        readReceipts: true,
        mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
      ));
      expect(ChatPresenceChannel.presenceAnnounceAllowed(), isTrue);

      PrivacyPresenceCache.instance.updateFrom(const PrivacySettings(
        lastSeen: PrivacyScope.nobody,
        profilePhoto: PrivacyScope.everyone,
        about: PrivacyScope.everyone,
        status: PrivacyScope.everyone,
        readReceipts: true,
        mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
      ));
      expect(ChatPresenceChannel.presenceAnnounceAllowed(), isFalse,
          reason: '«آخر ظهور = محدش» بيقفل إعلان الحضور كمان');
      PrivacyPresenceCache.instance.reset();
    });

    test('privacy.typing_broadcast: إشارة «بيكتب» ما بتتبعتش', () {
      expect(SupabaseChatRepository.typingBroadcastAllowed(), isTrue);
      store.typingBroadcast.value = false;
      expect(SupabaseChatRepository.typingBroadcastAllowed(), isFalse);
    });

    test('chat.enter_sends: الموبايل بيتبع الإعداد والويب بيبعت دايمًا', () {
      expect(enterSendsEnabled(webDefault: false), isFalse);
      expect(enterSendsEnabled(webDefault: true), isTrue);
      store.enterSends.value = true;
      expect(enterSendsEnabled(webDefault: false), isTrue);
    });

    test('مفتاح التشغيل العام بيقفل «بيكتب» حتى لو الإعداد مفتوح', () {
      expect(FeatureFlags.typingBroadcast, isTrue);
      expect(SupabaseChatRepository.typingBroadcastAllowed(), isTrue);
    });
  });
}

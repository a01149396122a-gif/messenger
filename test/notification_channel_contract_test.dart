// test-quality: عقد بين ملفات — بيقرا المانيفست وكود كوتلن ودالة البوش
// والدارت، وبيقارن ثوابت مكتوبة في أربع أماكن. مفيش شبكة ولا حالة بيت.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// عقد قناة إشعارات النظام (عيب عبدالله ٣٠ ديسمبر: «صوت الإشعار»).
///
/// ليه تست على ملفات مش على دالة؟ لأن الصوت على أندرويد ٨+ بيتحدد من
/// **القناة**، والقناة دي بتتعمل في مكان وبتتطلب في مكان تاني:
///
///  * النظام (Google Play Services) بيرسم إشعار الرسالة والتطبيق مقفول،
///    وبيستخدم القناة المكتوبة في حمولة FCM (`supabase/functions/push`) أو
///    الافتراضية في `AndroidManifest`.
///  * التطبيق هو اللي بيعمل القناة دي (`RasayelNotificationChannels.kt`).
///
/// لو الأسماء اختلفت في أي مكان، أندرويد بيعمل قناة احتياطية صامتة بأهمية
/// منخفضة — يعني **الإشعار ييجي من غير صوت ولا نافذة**، ومحدش يعرف ليه
/// لأن كل ملف لوحده شكله صح. التست ده بيمنع الاختلاف ده.
void main() {
  String read(String path) {
    final File file = File(path);
    expect(file.existsSync(), isTrue, reason: 'الملف مش موجود: $path');
    return file.readAsStringSync();
  }

  /// أول مطابقة لمجموعة واحدة، أو رسالة فشل واضحة.
  String match1(String text, RegExp pattern, String what) {
    final RegExpMatch? match = pattern.firstMatch(text);
    expect(match, isNotNull, reason: 'مفيش $what في الملف');
    return match!.group(1)!.trim();
  }

  group('قناة إشعارات النظام — نفس الاسم في كل مكان', () {
    test('المانيفست ودالة البوش والدارت وكوتلن بيسموا القناة نفس الاسم', () {
      final String manifest = read('android/app/src/main/AndroidManifest.xml');
      final String push = read('supabase/functions/push/index.ts');
      final String dart = read('lib/data/notification_service.dart');
      final String kotlin = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationChannels.kt',
      );

      final String manifestChannel = match1(
        manifest,
        RegExp(
          r'com\.google\.firebase\.messaging\.default_notification_channel_id"\s*'
          r'android:value="([^"]+)"',
        ),
        'قناة افتراضية في المانيفست',
      );
      // القناة الافتراضية في دالة البوش بقت من ملف مشترك (patch_215):
      // الجهاز بياخد قناته حسب وضعه المسجّل، والافتراضي هو قناة الصوت.
      final String alertMode =
          read('supabase/functions/_shared/push_alert_mode.ts');
      final String pushChannel = match1(
        alertMode,
        RegExp(r'export const CHANNEL_LOUD = "([^"]+)"'),
        'القناة الافتراضية في حمولة FCM',
      );
      final String dartChannel = match1(
        dart,
        RegExp(r"static const String _channelId = '([^']+)'"),
        'قناة الدارت',
      );
      final String kotlinChannel = match1(
        kotlin,
        RegExp(r'const val LEGACY_CHANNEL_V2 = "([^"]+)"'),
        'ثابت القناة في كوتلن',
      );

      expect(push.contains('channel_id: channelId'),
          isTrue,
          reason: 'حمولة FCM لازم تستخدم قناة الجهاز (patch_215) مش قناة '
              'ثابتة، وإلا «صامت/مقفول» مايسريش والتطبيق مقفول');
      expect(pushChannel, manifestChannel,
          reason: 'حمولة FCM بتطلب قناة مش هي الافتراضية في المانيفست');
      expect(dartChannel, manifestChannel,
          reason: 'مسار flutter_local_notifications بيعمل قناة غير اللي '
              'النظام بيرسم عليها');
      expect(kotlinChannel, manifestChannel,
          reason: 'الجسر الأصلي بيعمل قناة غير اللي النظام بيرسم عليها');
    });

    test('القناة بتتعمل بأهمية عالية وصوت إشعار النظام', () {
      final String kotlin = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationChannels.kt',
      );
      // البلوك اللي بيعمل قناة FCM: من اسم الثابت لحد قوس الإغلاق.
      final int start = kotlin.indexOf('LEGACY_CHANNEL_V2,');
      expect(start, isNot(-1), reason: 'مفيش إنشاء لقناة FCM في كوتلن');
      final String block = kotlin.substring(start, start + 1200);

      expect(block.contains('IMPORTANCE_HIGH'), isTrue,
          reason: 'قناة FCM من غير أهمية عالية = مفيش نافذة فوق الشاشة');
      expect(
        block.contains('Settings.System.DEFAULT_NOTIFICATION_URI'),
        isTrue,
        reason: 'قناة FCM من غير صوت: ده بالظبط «الإشعار من غير صوت»',
      );
      expect(block.contains('enableVibration(true)'), isTrue,
          reason: 'قناة FCM من غير اهتزاز');
    });

    test('الجسر بيعمل القناة قبل أي إشعار (مش على أول عرض)', () {
      final String kotlin = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationChannels.kt',
      );
      final int baseStart = kotlin.indexOf('fun ensureBaseChannels');
      expect(baseStart, isNot(-1), reason: 'مفيش ensureBaseChannels');
      final int baseEnd = kotlin.indexOf('fun migrateFromLegacyV2IfNeeded');
      expect(baseEnd, greaterThan(baseStart));
      final String base = kotlin.substring(baseStart, baseEnd);

      expect(base.contains('LEGACY_CHANNEL_V2'), isTrue,
          reason: 'القناة اللي النظام بيرسم عليها مش بتتعمل في التهيئة، '
              'فأول إشعار والتطبيق مقفول بيقع على قناة احتياطية صامتة');
    });
  });

  group('أشكال التنبيه بتحيل على قنوات موجودة فعلًا', () {
    test('قنوات «صامت» و«باهت» معرّفة في الجسر الأصلي', () {
      final String alerts = read('lib/core/settings/notification_alerts.dart');
      final String bridge = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationBridge.kt',
      );

      final RegExp channelLiteral = RegExp(r"'(messages_[a-z0-9_]+_v1)'");
      final Set<String> referenced = channelLiteral
          .allMatches(alerts)
          .map((RegExpMatch m) => m.group(1)!)
          .toSet();

      expect(referenced, isNotEmpty,
          reason: 'أشكال التنبيه مش بتحيل على أي قناة — الصوت والاهتزاز '
              'مش بيتحكموا من الإعدادات');

      for (final String channel in referenced) {
        expect(bridge.contains('"$channel"'), isTrue,
            reason: 'شكل التنبيه بيطلب القناة $channel والجسر الأصلي '
                'معرفهاش — أندرويد هيعمل قناة احتياطية صامتة');
      }
    });

    test('«صامت» مش بيتعمل بصوت، و«باهت» بأهمية منخفضة', () {
      final String kotlin = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationChannels.kt',
      );
      // القناة الصامتة: صوتها null (بيتبني في buildChannel عبر soundUri).
      expect(kotlin.contains('setSound(null, null)'), isTrue,
          reason: 'مفيش مسار لقناة من غير صوت');
      expect(kotlin.contains('CHANNEL_QUIET'), isTrue,
          reason: 'قناة «باهت» مش موجودة في الجسر');
    });
  });
}

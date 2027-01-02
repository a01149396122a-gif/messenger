// test-quality: منطق بحت + عقد بين ملفات (بيقرا ملف السيرفر وكوتلن).
// مفيش شبكة ولا فعل واجهة.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/notification_alerts.dart';
import 'package:messenger/data/notifications/push_alert_mode.dart';

/// وضع التنبيه لكل جهاز (patch_215).
///
/// العيب اللي بيقفله: إعدادات الإشعارات في التطبيق («صوت/اهتزاز» و«صامت/
/// باهت/مقفول») مكانت بتأثر على الإشعار اللي بيرسمه النظام والتطبيق مقفول —
/// فالإشعار كان بيرن وبيوصل رغم اختيار المستخدم.
void main() {
  group('اختيار المستخدم → وضع الجهاز', () {
    test('«مقفول» = مفيش إشعار خالص للجهاز', () {
      expect(
        pushAlertModeFor(
            alert: NotificationAlert.off, sound: true, vibrate: true),
        PushAlertMode.off,
      );
    });

    test('«باهت» و«صامت» بيفضلوا زي ما هم', () {
      expect(
        pushAlertModeFor(
            alert: NotificationAlert.faded, sound: true, vibrate: true),
        PushAlertMode.faded,
      );
      expect(
        pushAlertModeFor(
            alert: NotificationAlert.silent, sound: true, vibrate: true),
        PushAlertMode.silent,
      );
    });

    test('«صوت واهتزاز» + الصوت مقفول = صامت (مش رنة)', () {
      expect(
        pushAlertModeFor(
            alert: NotificationAlert.loud, sound: false, vibrate: true),
        PushAlertMode.silent,
      );
      expect(
        pushAlertModeFor(
            alert: NotificationAlert.loud, sound: false, vibrate: false),
        PushAlertMode.silent,
      );
    });

    test('«صوت واهتزاز» + الصوت شغال = صوت', () {
      expect(
        pushAlertModeFor(
            alert: NotificationAlert.loud, sound: true, vibrate: false),
        PushAlertMode.loud,
      );
    });

    test('كل شكل تنبيه ليه وضع — مفيش حالة بتوقع على الافتراضي بالغلط', () {
      for (final NotificationAlert alert in NotificationAlert.values) {
        for (final bool sound in <bool>[true, false]) {
          for (final bool vibrate in <bool>[true, false]) {
            final PushAlertMode mode = pushAlertModeFor(
                alert: alert, sound: sound, vibrate: vibrate);
            if (alert == NotificationAlert.off) {
              expect(mode, PushAlertMode.off);
            } else if (alert == NotificationAlert.loud && sound) {
              expect(mode, PushAlertMode.loud);
            } else if (alert == NotificationAlert.loud) {
              expect(mode, PushAlertMode.silent,
                  reason: 'الصوت مقفول لازم يمنع الرنة');
            }
          }
        }
      }
    });

    test('القيم المكتوبة في الداتابيز هي اللي السيرفر بيفهمها', () {
      expect(
        PushAlertMode.values.map((PushAlertMode m) => m.wire).toList(),
        <String>['loud', 'silent', 'faded', 'off'],
      );
    });
  });

  group('العقد مع السيرفر وكوتلن', () {
    String read(String path) {
      final File file = File(path);
      expect(file.existsSync(), isTrue, reason: 'الملف مش موجود: $path');
      return file.readAsStringSync();
    }

    test('السيرفر بيعرف نفس الأوضاع الأربعة', () {
      final String server =
          read('supabase/functions/_shared/push_alert_mode.ts');
      for (final PushAlertMode mode in PushAlertMode.values) {
        expect(server.contains('"${mode.wire}"'), isTrue,
            reason: 'السيرفر مش بيعرف الوضع ${mode.wire} — '
                'الجهاز هيبعت قيمة السيرفر مش فاهمها');
      }
    });

    test('السيرفر بيستخدم نفس أسماء قنوات أندرويد اللي التطبيق بيعملها', () {
      final String server =
          read('supabase/functions/_shared/push_alert_mode.ts');
      final String kotlin = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationChannels.kt',
      );

      // كل قناة بتبعت في حمولة FCM لازم يكون التطبيق عملها، وإلا أندرويد
      // بيعمل قناة احتياطية صامتة.
      final RegExp channelName = RegExp(r'"messages_channel_v2[a-z_]*"');
      final Set<String> used = channelName
          .allMatches(server)
          .map((RegExpMatch m) => m.group(0)!.replaceAll('"', ''))
          .toSet();
      expect(used, isNotEmpty, reason: 'مفيش أسماء قنوات في ملف السيرفر');

      for (final String channel in used) {
        expect(kotlin.contains('"$channel"'), isTrue,
            reason: 'السيرفر بيبعت على القناة $channel والتطبيق مش بيعملها');
      }
    });

    test('قناة «صامت» بتتعمل من غير صوت و«باهت» بأهمية منخفضة', () {
      final String kotlin = read(
        'packages/rasayel_native_bridge/android/src/main/kotlin/'
        'com/abdullah/messenger/notifications/RasayelNotificationChannels.kt',
      );
      final int silentAt = kotlin.indexOf('FCM_CHANNEL_SILENT,');
      expect(silentAt, isNot(-1), reason: 'قناة النظام الصامتة مش موجودة');
      final String silentBlock = kotlin.substring(silentAt, silentAt + 700);
      expect(silentBlock.contains('setSound(null, null)'), isTrue,
          reason: 'قناة «صامت» ليها صوت');
      expect(silentBlock.contains('enableVibration(false)'), isTrue);

      final int quietAt = kotlin.indexOf('FCM_CHANNEL_QUIET,');
      expect(quietAt, isNot(-1), reason: 'قناة «باهت» مش موجودة');
      final String quietBlock = kotlin.substring(quietAt, quietAt + 700);
      expect(quietBlock.contains('IMPORTANCE_LOW'), isTrue,
          reason: '«باهت» لازم أهمية منخفضة عشان مايطلعش فوق الشاشة');
    });
  });
}

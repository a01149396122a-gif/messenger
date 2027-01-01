import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// خدمة أمامية (foreground service) بتخلي التطبيق عايش في الخلفية.
///
/// ليه؟ قناة الـ realtime بتقفل لما أندرويد يقتل العملية. الخدمة دي بتخلي
/// العملية عايشة، ومعاها إشعار ثابت منخفض الأهمية بيقوله إن التطبيق شغال.
///
/// المهمة نفسها فاضية: الشغل الحقيقي (الاستماع للرسايل) في الـ isolate
/// الرئيسي، والخدمة بس بتحمي العملية من القتل.
@pragma('vm:entry-point')
void keepAliveStartCallback() {
  FlutterForegroundTask.setTaskHandler(KeepAliveTaskHandler());
}

class KeepAliveTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class KeepAliveService {
  KeepAliveService._();

  // **مين بيبدأها:** `NotificationService.start` (بعد الدخول، والتطبيق في
  // المقدمة) و`didChangeAppLifecycleState` في حالة `resumed`.
  //
  // ممنوع تبدأ من حالة الخلفية: أندرويد 12+ بيرفض
  // (`ForegroundServiceStartNotAllowedException`).
  //
  // وممنوع تتوقف عند الرجوع للمقدمة: ده اللي كان بيحصل قبل كده، والنتيجة إن
  // الحماية الوحيدة لاستقبال الرسايل في الخلفية كانت بتتقفل كل مرة يرجع
  // المستخدم للتطبيق — والتطبيق يفضل صامت لحد ما يتفتح تاني.

  static const int _serviceId = 4211;
  static bool _initialized = false;
  static bool _busy = false;

  static void init() {
    if (_initialized) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'messenger_background',
        channelName: 'الرسايل في الخلفية',
        channelDescription:
            'إشعار ثابت بيبان وقت ما التطبيق شغال في الخلفية عشان الرسايل توصل.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
        enableVibration: false,
        playSound: false,
        showBadge: false,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    _initialized = true;
  }

  /// بيشغّل الخدمة. بيرجع true لو شغالة بعد النداء.
  static Future<bool> start() async {
    // على الويب `Platform` بيرمي UnsupportedError (dart:io مش موجود)،
    // فبنفحص الويب الأول قبل أي سؤال عن نظام التشغيل.
    if (kIsWeb || !Platform.isAndroid) return false;
    if (_busy) return false;
    _busy = true;
    try {
      init();
      if (await FlutterForegroundTask.isRunningService) return true;
      final result = await FlutterForegroundTask.startService(
        serviceId: _serviceId,
        notificationTitle: 'رسايل شغال في الخلفية',
        notificationText: 'بيستقبل الرسايل الجديدة',
        notificationInitialRoute: '/',
        callback: keepAliveStartCallback,
      );
      return result is ServiceRequestSuccess;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  static Future<void> stop() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (_) {
      // مفيش خدمة شغالة — تمام
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import '../../core/settings/app_settings_store.dart';
import '../../core/settings/notification_alerts.dart';
import '../../data/crash_reporting.dart';
import 'call_service.dart';

/// شاشة/إشعار المكالمة الواردة من النظام (شاشة القفل + الإشعار).
///
/// البلجن `flutter_callkit_incoming` هو اللي بيرسم الواجهة دي على أندرويد
/// (شاشة كاملة على القفل) وعلى iOS (CallKit). إحنا بنبعتله بس مين بيتصل
/// وبأي مكالمة، وبنستقبل منه: قبول / رفض / انتهاء.
class CallKitService {
  CallKitService._();

  static final CallKitService instance = CallKitService._();

  static const String _appName = 'رسايل';
  static const String _incomingChannel = 'المكالمات';
  static const String _missedChannel = 'مكالمات فائتة';

  /// مدة الرنين اللي الواجهة بتعرضها قبل ما تتحول لمكالمة فائتة.
  static const int _ringMs = 45000;

  bool _ready = false;
  StreamSubscription<CallEvent?>? _sub;

  /// بيبدأ يسمع أحداث شاشة المكالمة. لازم يتنادى مرة واحدة مع بداية
  /// الجلسة، وإلا القبول والرفض والإنهاء من شاشة النظام مش بيوصلوا
  /// للمحرك خالص (الحدث بيتشال لو مفيش سامع).
  Future<void> init() async {
    // CallKit أندرويد/iOS بس. على الويب مفيش بلجن أصلاً، ونده عليه بيرمي
    // MissingPluginException في اللوج من غير أي فايدة.
    if (kIsWeb) return;
    if (_ready) return;
    try {
      // التطبيق كان مقفول والمستخدم دوس «قبول»: البلجن بينادي الـhandle
      // ده بعد ما المحرك يقوم، والحدث العادي بيتبعت قبل ما حد يسمعه.
      FlutterCallkitIncoming.acceptCallHandle(_onColdAccept);
      _sub = FlutterCallkitIncoming.onEvent.listen(
        _onEvent,
        onError: (Object _) {},
      );
      _ready = true;
    } catch (error, stack) {
      // من غير البلجن (اختبارات/منصة مش مدعومة) التطبيق بيكمل عادي، بس
      // لو ده حصل على جهاز مستخدم يبقى شاشة المكالمة الواردة مش هتظهر خالص.
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'callkit_init',
        stage: 'callkit_init',
      );
    }
  }

  static void _onColdAccept(Map<dynamic, dynamic> data) {
    final callId = callIdOf(extra: data);
    if (callId.isEmpty) return;
    unawaited(CallService.instance.acceptFromCallKit(callId));
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
    _ready = false;
  }

  /// بتظهر مكالمة واردة من إشعار البوش (التطبيق مقفول أو في الخلفية).
  Future<void> showIncoming({
    required String callId,
    required String chatId,
    required String callerId,
    required String callerName,
  }) async {
    if (kIsWeb || callId.isEmpty) return;
    // الـisolate الخلفي (البوش والتطبيق مقفول) بيبدأ بقيم افتراضية، فالـstore
    // بيرجّع «صوت واهتزاز» دايمًا مهما كان اختيار المستخدم. نفس اللي
    // `NotificationService.showFromPush` بيعمله قبل ما يعرض.
    await NotificationAlertStore.instance.load();
    try {
      await FlutterCallkitIncoming.showCallkitIncoming(incomingParams(
        callId: callId,
        chatId: chatId,
        callerId: callerId,
        callerName: callerName,
      ));
    } catch (error, stack) {
      // لو CallKit فشل في صمت، التليفون التاني مبينورش خالص والمتصل قاعد
      // مستني. لازم يبان في اللوج عشان نعرف السبب — ويروح لتقرير خطأ.
      debugPrint('[CALLKIT_ERR] $error\n$stack');
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'callkit_show',
        stage: 'show_incoming',
        callId: callId,
      );
    }
  }

  /// اسم ملف الصوت الصامت في `android/app/src/main/res/raw/`.
  ///
  /// الاسم ده لازم يطابق اسم الملف بالظبط: البلجن بيحوّله لـresource في
  /// باكدج التطبيق. اسم مش موجود = رجوع لنغمة النظام الافتراضية، يعني
  /// الصمت بيضيع.
  static const String _silentRingtone = 'call_silent';

  /// القيمة اللي البلجن بيعتبرها «نغمة النظام الافتراضية».
  ///
  /// بنبعتها صريحة في حالة «صوت واهتزاز» عشان السلوك يفضل زي ما هو
  /// النهارده، مش عشان نغيّره.
  static const String _defaultRingtone = 'system_ringtone_default';

  /// «صامت» و«باهت» من غير صوت، و«صوت واهتزاز» زي ما هو.
  @visibleForTesting
  static bool alertIsSilent() =>
      !NotificationAlertStore.instance
          .valueOf(NotificationKind.call)
          .playsSound;

  /// باراميترز الإشعار الوارد. مفصولة عن الإرسال عشان الاختبار يتأكد إن
  /// «شكل الإشعار» بيوصل للبلجن فعلًا مش بس بيتحفظ.
  @visibleForTesting
  static CallKitParams incomingParams({
    required String callId,
    required String chatId,
    required String callerId,
    required String callerName,
  }) {
    final bool fullScreen =
        AppSettingsStore.instance.callNotificationStyle.value ==
            CallNotificationStyle.fullScreen;
    return CallKitParams(
      id: callId,
      nameCaller: callerName.isEmpty ? 'مستخدم' : callerName,
      appName: _appName,
      handle: 'مكالمة صوتية',
      type: 0,
      duration: _ringMs,
      extra: <String, dynamic>{
        'call_id': callId,
        'chat_id': chatId,
        'caller_id': callerId,
      },
      android: AndroidParams(
        isShowLogo: false,
        // «شريط أعلى» = من غير شاشة كاملة على القفل.
        isShowFullLockedScreen: fullScreen,
        backgroundColor: '#0B1220',
        textAccept: 'قبول',
        textDecline: 'رفض',
        // ملف صامت بدل نغمة النظام: الإشعار والشاشة زي ما هما، بس من غير
        // صوت. الاهتزاز مش مربوط بالباراميتر ده، فجهاز في الوضع العادي
        // هيفضل يهتز.
        ringtonePath: alertIsSilent() ? _silentRingtone : _defaultRingtone,
        incomingCallNotificationChannelName: _incomingChannel,
        missedCallNotificationChannelName: _missedChannel,
      ),
      ios: const IOSParams(
        handleType: 'generic',
        supportsVideo: false,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'voiceChat',
        audioSessionActive: true,
        configureAudioSession: true,
        includesCallsInRecents: true,
      ),
    );
  }

  /// أندرويد 14+ بيمنع شاشة المكالمة الكاملة على القفل من غير إذن خاص.
  ///
  /// مش بنطلبها لوحدنا وقت الإقلاع (مش عايزين نرمي المستخدم في الإعدادات
  /// من غير سبب) — بتتنادى من إعدادات التطبيق أو أول مرة يفتح مكالمة.
  Future<bool> ensureFullScreenPermission() async {
    if (kIsWeb) return false;
    try {
      if (await FlutterCallkitIncoming.canUseFullScreenIntent()) return true;
      return await FlutterCallkitIncoming.requestFullIntentPermission();
    } catch (_) {
      // الإذن ده المستخدم بيرفضه أو النظام بيمنعه — مش عطل في التطبيق.
      return false;
    }
  }

  /// إخفاء شاشة/إشعار المكالمة لما تخلص أو تتلغي.
  Future<void> endCall(String callId) async {
    if (kIsWeb || callId.isEmpty) return;
    try {
      await FlutterCallkitIncoming.endCall(callId);
    } catch (error, stack) {
      // شاشة/إشعار مكالمة فاضل معلّق بعد ما المكالمة خلصت: ده عطل بيشوّش
      // المستخدم (زرار رد لشاشة مش موجودة).
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'callkit_end',
        stage: 'end_call',
        callId: callId,
      );
    }
  }

  /// بيقفل شاشات/إشعارات المكالمات اللي مالهاش لازمة خلاص.
  ///
  /// [keep] بترجّع true لو الشاشة لسه لها معنى. أي شاشة تانية بتتقفل بـ
  /// [endCall]. من غير ده، مكالمة رنّت والتطبيق مقفول وسِيب فضلت شاشتها
  /// (وزرار قبول/رفض) معلّقة على الجهاز بعد ما المكالمة خلصت من الطرف التاني.
  Future<void> reconcile(Future<bool> Function(String callId) keep) async {
    if (kIsWeb) return;
    try {
      final active = await FlutterCallkitIncoming.activeCalls();
      for (final call in active) {
        final id = callIdOf(extra: call.extra, fallback: call.id);
        if (id.isEmpty) continue;
        if (await keep(id)) continue;
        await endCall(id);
      }
    } catch (error) {
      // من غير البلجن (اختبارات/منصة مش مدعومة) أو لو الواجهة مش متاحة:
      // مش عطل في المكالمة نفسها، والتطبيق بيكمل.
      debugPrint('[CALLKIT_ERR] reconcile: $error');
    }
  }

  void _onEvent(CallEvent? event) {
    if (event == null) return;
    switch (event) {
      case CallEventActionCallAccept(:final callKitParams):
        unawaited(
          CallService.instance.acceptFromCallKit(_callIdOf(callKitParams)),
        );
        break;
      case CallEventActionCallDecline(:final callKitParams):
        unawaited(
          CallService.instance.declineFromCallKit(_callIdOf(callKitParams)),
        );
        break;
      case CallEventActionCallTimeout(:final id):
        // الرنين خلص ومحدش رد: دي «فائتة». قبل كده كانت بتتكتب declined
        // والمتصل يشوف «الطرف التاني رفض» وهو ما ردّش أصلًا.
        unawaited(CallService.instance.timeoutFromCallKit(id));
        break;
      case CallEventActionCallEnded(:final callKitParams):
        // «إنهاء» من شاشة النظام مش رفض. لو المكالمة شغالة، لازم تتقفل
        // فعلًا؛ الرفض بيرجع فورًا لأي مكالمة مش بترن.
        unawaited(
          CallService.instance.endFromCallKit(_callIdOf(callKitParams)),
        );
        break;
      default:
        break;
    }
  }

  static String _callIdOf(CallKitParams params) =>
      callIdOf(extra: params.extra, fallback: params.id);

  /// رقم المكالمة من حدث CallKit: الـextra هو مصدرنا (بنحط فيه رقم
  /// المكالمة)، ورقم البلجن احتياطي لو الـextra ناقص.
  static String callIdOf({Map<dynamic, dynamic>? extra, String? fallback}) {
    final fromExtra = extra?['call_id'];
    if (fromExtra is String && fromExtra.isNotEmpty) return fromExtra;
    return fallback ?? '';
  }
}

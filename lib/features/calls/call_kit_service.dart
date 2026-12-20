import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import 'call_service.dart';

/// شاشة/إشعار المكالمة الواردة من النظام (شاشة القفل + الإشعار).
///
/// البلجن `flutter_callkit_incoming` هو اللي بيرسم الواجهة دي على أندرويد
/// (شاشة كاملة على القفل) وعلى iOS (CallKit). إحنا بنبعتله بس مين بيتصل
/// وبأي مكالمة، وبنستقبل منه: قبول / رفض / انتهاء.
class CallKitService {
  CallKitService._();

  static final CallKitService instance = CallKitService._();

  static const String _appName = 'الرسائل';
  static const String _incomingChannel = 'المكالمات';
  static const String _missedChannel = 'مكالمات فائتة';

  /// مدة الرنين اللي الواجهة بتعرضها قبل ما تتحول لمكالمة فائتة.
  static const int _ringMs = 45000;

  bool _ready = false;
  StreamSubscription<CallEvent?>? _sub;

  Future<void> init() async {
    // CallKit أندرويد/iOS بس. على الويب مفيش بلجن أصلاً، ونده عليه بيرمي
    // MissingPluginException في اللوج من غير أي فايدة.
    if (kIsWeb) return;
    if (_ready) return;
    try {
      _sub = FlutterCallkitIncoming.onEvent.listen(
        _onEvent,
        onError: (Object _) {},
      );
      _ready = true;
    } catch (_) {
      // من غير البلجن (اختبارات/منصة مش مدعومة) التطبيق بيكمل عادي
    }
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
    try {
      await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
        id: callId,
        nameCaller: callerName.isEmpty ? 'مكالمة صوتية' : callerName,
        appName: _appName,
        handle: 'مكالمة صوتية',
        type: 0,
        duration: _ringMs,
        extra: <String, dynamic>{
          'call_id': callId,
          'chat_id': chatId,
          'caller_id': callerId,
        },
        android: const AndroidParams(
          isShowLogo: false,
          isShowFullLockedScreen: true,
          backgroundColor: '#0B1220',
          textAccept: 'قبول',
          textDecline: 'رفض',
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
      ));
    } catch (_) {
      // الإشعار مش حرج: لو فشل، البث بيوصل والتطبيق بيعرض الشاشة بنفسه
    }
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
      return false;
    }
  }

  /// إخفاء شاشة/إشعار المكالمة لما تخلص أو تتلغي.
  Future<void> endCall(String callId) async {
    if (kIsWeb || callId.isEmpty) return;
    try {
      await FlutterCallkitIncoming.endCall(callId);
    } catch (_) {}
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
        unawaited(CallService.instance.declineFromCallKit(id));
        break;
      case CallEventActionCallEnded(:final callKitParams):
        unawaited(
          CallService.instance.declineFromCallKit(_callIdOf(callKitParams)),
        );
        break;
      default:
        break;
    }
  }

  static String _callIdOf(CallKitParams params) {
    final fromExtra = params.extra?['call_id'];
    if (fromExtra is String && fromExtra.isNotEmpty) return fromExtra;
    return params.id;
  }
}

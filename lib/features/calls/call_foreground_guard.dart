import 'dart:async';

import '../../data/self_setup_channel.dart';
import 'call_service.dart';

/// بيشغّل الخدمة الأمامية طول المكالمة وبس — أوتوماتيك، من غير أي موافقة.
///
/// ليه؟ من غير الخدمة دي النظام بيعتبر التطبيق في الخلفية وقت المكالمة
/// وبيقتله على أجهزة كتير (خصوصًا الصينية)، فالصوت بيقطع.
///
/// مفيش أي حاجة بتظهر للمستخدم ومفيش إذن بيتطلب: الإشعار الجاري بتاع
/// الخدمة هو إشعار النظام المعتاد للمكالمة الشغّالة.
class CallForegroundGuard {
  CallForegroundGuard._();

  static final CallForegroundGuard instance = CallForegroundGuard._();

  StreamSubscription<CallUiState>? _sub;
  bool _running = false;

  /// بيتنادى مرة واحدة عند الإقلاع؛ النداء التاني مش بيعمل حاجة.
  void start(CallService calls) {
    _sub ??= calls.states.listen(sync);
  }

  /// بتتظبط مع كل حالة مكالمة: شغّالة طول المكالمة، مقفولة بعدها.
  void sync(CallUiState state) {
    final busy = state.phase != CallPhase.idle && state.phase != CallPhase.ended;
    if (busy == _running) return;
    _running = busy;
    unawaited(
      busy
          ? SelfSetupChannel.startCallForegroundService()
          : SelfSetupChannel.stopCallForegroundService(),
    );
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

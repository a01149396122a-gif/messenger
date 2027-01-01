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

  /// آخر اسم اتبعت للخدمة. الاسم ممكن يوصل بعد ما المكالمة تبدأ (من
  /// البروفايل)، فبنعيد تشغيل الخدمة لما يتغيّر عشان الإشعار يقول اسم
  /// الشخص بدل نص عام.
  String _peerName = '';

  /// بيتنادى مرة واحدة عند الإقلاع؛ النداء التاني مش بيعمل حاجة.
  void start(CallService calls) {
    _sub ??= calls.states.listen(sync);
  }

  /// بتتظبط مع كل حالة مكالمة: شغّالة طول المكالمة، مقفولة بعدها.
  void sync(CallUiState state) {
    final busy = state.phase != CallPhase.idle && state.phase != CallPhase.ended;
    final name = busy ? state.peerName.trim() : '';
    // نفس الاسم ونفس الحالة: مفيش حاجة تتغيّر في الإشعار.
    if (busy == _running && name == _peerName) return;
    _running = busy;
    _peerName = name;
    unawaited(
      busy
          ? SelfSetupChannel.startCallForegroundService(peerName: name)
          : SelfSetupChannel.stopCallForegroundService(),
    );
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

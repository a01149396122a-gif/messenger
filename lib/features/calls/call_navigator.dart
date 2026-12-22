import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_motion.dart';
import 'call_screen.dart';
import 'call_service.dart';

/// مفتاح النافيجيتور العام.
///
/// شاشة المكالمة بتتفتح من مكانين مالهمش علاقة بالمحادثة: بث وارد، أو
/// إشعار CallKit. فبنستخدم المفتاح ده بدل ما ندوّر على context.
final GlobalKey<NavigatorState> callNavigatorKey = GlobalKey<NavigatorState>();

/// بيتحط حوالين التطبيق كله: بيسمع حالة المكالمة ويفتح/يقفل الشاشة.
class CallScreenHost extends StatefulWidget {
  const CallScreenHost({super.key, required this.child});

  final Widget child;

  @override
  State<CallScreenHost> createState() => _CallScreenHostState();
}

class _CallScreenHostState extends State<CallScreenHost> {
  StreamSubscription<CallUiState>? _sub;
  StreamSubscription<String>? _notices;
  Route<void>? _route;

  @override
  void initState() {
    super.initState();
    _sub = CallService.instance.states.listen(_onState);
    // رسايل المكالمة اللي بتوصل بعد ما الشاشة تقفل (إلغاء ما اتأكدش
    // على السيرفر، أو تحويل السماعة فشل). الحاضنة هي المكان الوحيد اللي
    // بيفضل موجود بعد قفل الشاشة.
    _notices = CallService.instance.notices.listen(_showNotice);
    // ممكن تكون مكالمة بدأت قبل ما الواجهة تتركب
    _onState(CallService.instance.state);
  }

  void _showNotice(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _notices?.cancel();
    super.dispose();
  }

  void _onState(CallUiState state) {
    final navigator = callNavigatorKey.currentState;
    if (navigator == null) return;
    final shouldShow = state.phase != CallPhase.idle;
    if (shouldShow && _route == null) {
      // شاشة المكالمة: FullScreen بتكبير من 0.96 لـ1 مع fade (جدول ٣).
      final route = appScalePageRoute<void>((_) => const CallScreen());
      _route = route;
      unawaited(navigator.push(route));
    } else if (!shouldShow && _route != null) {
      final route = _route!;
      _route = null;
      // بنشيلها بالـroute نفسها مش بـpop: شاشة المكالمة فيها
      // PopScope(canPop: false) عشان الزرار الخلفي ينهي المكالمة، وده
      // بيخلّي pop العادي (ومنه maybePop) يترفض وتفضل الشاشة عالقة.
      try {
        navigator.removeRoute(route);
      } catch (_) {
        // اتنزعت خلاص: مفيش حاجة نعملها
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

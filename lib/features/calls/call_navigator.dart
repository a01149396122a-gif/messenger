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

/// شاشة المكالمة المفتوحة دلوقتي (واحدة بس).
///
/// قبل كده المرجع ده كان جوه حالة الحاضنة، والشاشة مكانتش تعرفه. لما
/// الحاضنة تضيّع المرجع (مرحلة الخدمة مش `idle` وقت «إغلاق»، أو الشاشة
/// اتفتحت قبل ما الحاضنة تترّكب) زرار «إغلاق» كان بيبان ميّت والشاشة
/// بتفضل فوق المحادثة. دلوقتي المرجع مشترك والشاشة تقدر تشيل نفسها.
Route<void>? _callRoute;

/// بتشيل شاشة المكالمة لو مفتوحة، وتصفّر المرجع بتاعها.
///
/// بنشيلها بالـroute نفسها مش بـpop: الشاشة فيها `PopScope(canPop: false)`
/// عشان زرار الرجوع ينهي المكالمة، فـpop (ومنه maybePop) بيترفض.
///
/// [route] احتياطي من الشاشة نفسها لو مرجع الحاضنة ضاع: الشاشة بتبعت
/// الـroute اللي هي مركّبة فيه.
void dismissCallScreen([Route<void>? route]) {
  final target = _callRoute ?? route;
  _callRoute = null;
  if (target == null) return;
  try {
    target.navigator?.removeRoute(target);
  } catch (error) {
    // اتنزعت خلاص: مفيش حاجة نعملها
    debugPrint('[call] $error');
  }
}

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
    if (shouldShow && _callRoute == null) {
      // شاشة المكالمة: FullScreen بتكبير من 0.96 لـ1 مع fade (جدول ٣).
      final route = appScalePageRoute<void>((_) => const CallScreen());
      _callRoute = route;
      unawaited(navigator.push(route));
    } else if (!shouldShow) {
      dismissCallScreen();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

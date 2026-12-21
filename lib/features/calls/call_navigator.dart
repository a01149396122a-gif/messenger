import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../theme/design_tokens.dart';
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
  Route<void>? _route;

  @override
  void initState() {
    super.initState();
    _sub = CallService.instance.states.listen(_onState);
    // ممكن تكون مكالمة بدأت قبل ما الواجهة تتركب
    _onState(CallService.instance.state);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onState(CallUiState state) {
    final navigator = callNavigatorKey.currentState;
    if (navigator == null) return;
    final shouldShow = state.phase != CallPhase.idle;
    if (shouldShow && _route == null) {
      final route = PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: AppMotion.base.normal,
        reverseTransitionDuration: AppMotion.base.fast,
        pageBuilder: (_, __, ___) => const CallScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      );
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

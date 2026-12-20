import 'dart:async';

import 'package:flutter/widgets.dart';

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
  bool _showing = false;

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
    if (shouldShow && !_showing) {
      _showing = true;
      unawaited(navigator.push(
        PageRouteBuilder<void>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 180), // design-lint: ok
          pageBuilder: (_, __, ___) => const CallScreen(),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ));
    } else if (!shouldShow && _showing) {
      // الشاشة هي اللي بتقفل نفسها لما توصل idle. لو قفلناها من هنا كمان
      // كنا هنقفل الشاشة اللي تحتها بالغلط.
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

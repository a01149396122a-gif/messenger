import 'package:flutter/material.dart';

import '../../data/app_lock_service.dart';
import 'lock_screen.dart';

/// بوابة القفل: بتتحط فوق كل شاشات التطبيق وجوّه حاضنة المكالمات.
///
/// ليه هنا بالظبط؟
/// - فوق كل الشاشات: القفل بيغطي المحادثات والإعدادات وأي route، حتى لو
///   التطبيق اتفتح من إشعار أو من رابط مباشر.
/// - جوّه `CallScreenHost`: المكالمة الواردة شاشتها بتتعرض فوق القفل،
///   فالقفل مش بيمنع مكالمة من إنها ترن أو تتفتح.
/// - الإشعارات مالهاش علاقة بالشجرة دي أصلاً: الخدمة بتعرض الإشعار وهي
///   شغالة حتى والتطبيق مقفول.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final service = AppLockService.instance;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      service.didPause();
    } else if (state == AppLifecycleState.resumed) {
      service.didResume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = AppLockService.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: service.locked,
      builder: (context, locked, child) {
        final showLock = locked && service.enabled.value;
        return Stack(
          children: <Widget>[
            // المحتوى بيفضل في الشجرة (حالته وسكروله محفوظين) بس متغطي
            // بشاشة معتمة، فمفيش أي حاجة منه بتبان ولا بتتقرأ.
            ExcludeSemantics(
              excluding: showLock,
              child: TickerMode(enabled: !showLock, child: child),
            ),
            if (showLock)
              const Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: AppLockScreen(),
                ),
              ),
          ],
        );
      },
      child: widget.child,
    );
  }
}

import 'dart:async';

/// "أنا هنا دلوقتي" — بنقولها للسيرفر كل ٥ دقايق طول ما التطبيق في المقدمة.
///
/// مالك واحد للنبضة: الخدمة دي، **والتطبيق في المقدمة بس**. `App` بيوقفها
/// عند `paused`/`detached` ويشغّلها تاني عند `resumed` — في الخلفية
/// الإشعارات مسؤولية FCM، والنبضة لو كملت هناك كانت هتمنع الإشعار اللي
/// المستخدم مستنيه.
///
/// الفترة نفسها في [PresenceService.interval] (٥ دقايق)؛ مفيش هنا نبضة كل
/// ٢٠ ثانية ولا نافذة ٣٠ ثانية، والسبب في التعليق اللي تحت.
class PresenceService {
  // ٥ دقايق مش ٢٠ ثانية.
  //
  // السبب اللي كان مكتوب فوق (تجنّب إشعارين لرسالة واحدة) اتغيّر: دالة
  // الإشعارات بقت **مبتستبعدش** حد بحسب last_seen_at خالص — السكوت بقى
  // على الجهاز نفسه. يعني النبضة كل ٢٠ ثانية كانت ١٨٠ طلب في الساعة على
  // الفاضي: نت وبطارية وحصة سوبابايز.
  PresenceService({this.interval = const Duration(minutes: 5)}); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  static final PresenceService instance = PresenceService();

  final Duration interval;

  Timer? _timer;
  Future<void> Function()? _ping;
  bool _inFlight = false;

  bool get running => _timer != null;

  void start(Future<void> Function() ping) {
    _ping = ping;
    if (_timer != null) {
      unawaited(_pingOnce());
      return;
    }
    unawaited(_pingOnce());
    _timer = Timer.periodic(interval, (_) => unawaited(_pingOnce()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _ping = null;
  }

  Future<void> _pingOnce() async {
    final ping = _ping;
    if (ping == null || _inFlight) return;
    _inFlight = true;
    try {
      await ping();
    } catch (_) {
      // نت أو صلاحيات — النبضة الجاية بتحاول تاني
    } finally {
      _inFlight = false;
    }
  }
}

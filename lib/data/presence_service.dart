import 'dart:async';

import 'perf_log.dart';

/// "أنا هنا دلوقتي" — بنقولها للسيرفر بانتظام طول ما التطبيق شغال.
///
/// ليه ده مهم: دالة الإشعارات بتسيب المستخدم اللي `last_seen_at` بتاعه
/// أحدث من 30 ثانية، لأنه قاعد قدام الشاشة والريل تايم بيوصله. لو النبضة
/// دي متأخرة (كانت كل 60 ثانية ومن شاشة واحدة بس)، السيرفر بيبعت FCM
/// لمستخدم شغال، والريل تايم كمان بيعرض إشعار — يعني إشعارين لرسالة واحدة.
///
/// عشان كده بقى فيه مالك واحد للنبضة: الخدمة دي، كل 20 ثانية، **والتطبيق
/// في المقدمة بس**. `App` بيوقفها عند `paused`/`detached` ويشغّلها تاني عند
/// `resumed` — في الخلفية الإشعارات مسؤولية FCM، والنبضة لو كملت هناك كانت
/// هتمنع الإشعار اللي المستخدم مستنيه.
/// الـ 20 ثانية أقل من نافذة الـ 30 ثانية في دالة push، فمفيش لحظة بيبان
/// فيها المستخدم غايب وهو قدام الشاشة.
class PresenceService {
  PresenceService({this.interval = const Duration(seconds: 20)}); // design-lint: ok (مؤقت أو مهلة، مش حركة)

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
    _timer = Timer.periodic(interval, (_) {
      PerfLog.tick('presence.ping');
      unawaited(_pingOnce());
    });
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

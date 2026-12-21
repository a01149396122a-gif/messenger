import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'link_probe.dart';
import 'network_status.dart';

/// مالك اشتراك user:<uid> الوحيد. الإشعارات والمكالمات والقايمة
/// بياخدوا الأحداث من نفس القناة بدل ما كل واحدة تفتح اشتراك لوحدها.
class UserRealtime {
  UserRealtime._();

  static final instance = UserRealtime._();
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _calls = StreamController<Map<String, dynamic>>.broadcast();
  final _connected = StreamController<String>.broadcast();
  final _receipts = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Stream<Map<String, dynamic>> get calls => _calls.stream;
  Stream<String> get reconnected => _connected.stream;

  /// إشارات القراءة والتسليم من كل المحادثات على قناة المستخدم.
  ///
  /// نفس الإشارة بتتبعت على قناة المحادثة كمان، بس قناة المحادثة بتتقفل مع
  /// الشاشة وبتعيد الاشتراك لوحدها، وإحنا شوفنا علامة التسليم بتوصل على
  /// قناة المستخدم أكيد. الشاشة بتسمع هنا عشان العلامة تتحرك في نفس اللحظة
  /// من غير ما تستنى دورة التأمين.
  Stream<Map<String, dynamic>> get receipts => _receipts.stream;

  RealtimeChannel? _channel;
  String? _uid;
  int _generation = 0;

  /// فحص الشبكة بعد ما الاشتراك يقع، وإعادة الفحص طول ما إحنا أوفلاين.
  Timer? _linkCheck;
  Timer? _linkRetry;

  /// هل قناة user:<uid> مشتركة فعلًا دلوقتي؟
  ///
  /// بيتقرأ من الأماكن اللي بتستخدم القناة كشبكة أمان (قراءة جدول المكالمات
  /// مثلًا): طول ما الاشتراك سليم مفيش داعي نضرب السيرفر كل شوية.
  bool get isConnected => _connectedOnce;

  bool _connectedOnce = false;

  static Map<String, dynamic> payloadOf(Map<String, dynamic> event) {
    final nested = event['payload'];
    return nested is Map ? Map<String, dynamic>.from(nested) : event;
  }

  Future<void> useUser(String? uid) async {
    if (uid == _uid && (_channel != null || uid == null)) return;
    final generation = ++_generation;
    _uid = uid;
    final previous = _channel;
    _channel = null;
    _connectedOnce = false;
    if (previous != null) {
      try {
        await Supabase.instance.client.removeChannel(previous);
      } catch (_) {
        // ممكن يكون اتقفل بالفعل.
      }
    }
    if (uid == null || generation != _generation) return;
    var connectedBefore = false;
    try {
      final channel = Supabase.instance.client.channel(
        'user:$uid',
        opts: const RealtimeChannelConfig(private: true),
      );
      _channel = channel;
      channel
          .onBroadcast(
              event: 'message_changed',
              callback: (event) {
                if (generation == _generation) _messages.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'call_changed',
              callback: (event) {
                if (generation == _generation) _calls.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'delivery_receipt',
              callback: (event) {
                if (generation == _generation) _receipts.add(payloadOf(event));
              })
          .onBroadcast(
              event: 'read_receipt',
              callback: (event) {
                if (generation == _generation) _receipts.add(payloadOf(event));
              })
          .subscribe((status, _) {
        if (generation != _generation) return;
        if (status != RealtimeSubscribeStatus.subscribed) {
          if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.closed) {
            _connectedOnce = false;
            // الاشتراك وقع: ممكن تكون الشبكة قطعت (طيران) وممكن الوب
            // سوكت بس هو اللي ممنوع والنت شغال. فحص خفيف بعد لحظة
            // بيفرّق بينهم — ولو النت قاطع بنعلنه عشان الإرسال يدخل
            // الطابور فورًا بدل ما يستنى ٢٠ ثانية لكل رسالة.
            _scheduleLinkCheck(generation);
          }
          return;
        }
        _linkCheck?.cancel();
        _linkCheck = null;
        _linkRetry?.cancel();
        _linkRetry = null;
        // رجعنا متصلين: بنعلنها قبل أي حاجة عشان الطابور يتفرّغ.
        NetworkStatus.instance.reportLink(online: true);
        _connectedOnce = true;
        if (connectedBefore) _connected.add(uid);
        connectedBefore = true;
      });
    } catch (_) {
      if (generation == _generation) _channel = null;
    }
  }

  /// فحص الشبكة بعد وقوع الاشتراك، وإعادة الفحص طول ما إحنا أوفلاين.
  ///
  /// ليه تأخير؟ الاشتراك بيقع ويتصل تاني في ثانية على شبكة عادية، ومش
  /// عايزين الشريط يرفّ كل شوية. تلات ثواني كفاية نعرف إنها قطعة حقيقية.
  void _scheduleLinkCheck(int generation) {
    // على الويب المتصفح بيقول الحالة بنفسه؛ مفيش فحص هنا.
    if (kIsWeb) return;
    _linkCheck?.cancel();
    _linkCheck = Timer(const Duration(seconds: 3), () async { // design-lint: ok (مهلة شبكة، مش حركة)
      if (generation != _generation) return;
      final online = await probeLink();
      if (generation != _generation) return;
      NetworkStatus.instance.reportLink(online: online);
      if (online) return;
      // لسه أوفلاين: بنعيد الفحص كل ١٥ ثانية. السوكيت ممكن ياخد وقت
      // أطول من المستخدم، والرسايل المستنية محتاجة تعرف بسرعة.
      _linkRetry?.cancel();
      _linkRetry = Timer.periodic(const Duration(seconds: 15), (_) async { // design-lint: ok (مهلة شبكة، مش حركة)
        if (generation != _generation) {
          _linkRetry?.cancel();
          _linkRetry = null;
          return;
        }
        final back = await probeLink();
        if (generation != _generation) return;
        if (!back) return;
        _linkRetry?.cancel();
        _linkRetry = null;
        NetworkStatus.instance.reportLink(online: true);
      });
    });
  }
}

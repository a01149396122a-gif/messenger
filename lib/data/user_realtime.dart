import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// مالك اشتراك user:<uid> الوحيد. الإشعارات والمكالمات والقايمة
/// بياخدوا الأحداث من نفس القناة بدل ما كل واحدة تفتح اشتراك لوحدها.
class UserRealtime {
  UserRealtime._();

  static final instance = UserRealtime._();
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _calls = StreamController<Map<String, dynamic>>.broadcast();
  final _connected = StreamController<String>.broadcast();

  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Stream<Map<String, dynamic>> get calls => _calls.stream;
  Stream<String> get reconnected => _connected.stream;

  RealtimeChannel? _channel;
  String? _uid;
  int _generation = 0;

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
          .subscribe((status, _) {
        if (generation != _generation) return;
        if (status == RealtimeSubscribeStatus.subscribed) {
          if (connectedBefore) _connected.add(uid);
          connectedBefore = true;
          return;
        }
        // فشل الاشتراك أو اتقفل: بنفضّي القناة عشان أول نداء جاي لـ useUser
        // يعيد الاشتراك. قبل كده كنا بنسيبها مشغولة، فالاشتراك اللي فشل
        // مرة (شبكة وقت الدخول) كان يفضل ميت لحد الخروج والدخول تاني —
        // يعني مفيش إشعارات لحظية خالص، FCM بس.
        if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.closed ||
            status == RealtimeSubscribeStatus.timedOut) {
          _channel = null;
        }
      });
    } catch (_) {
      if (generation == _generation) _channel = null;
    }
  }
}

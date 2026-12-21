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
        if (generation != _generation ||
            status != RealtimeSubscribeStatus.subscribed) return;
        if (connectedBefore) _connected.add(uid);
        connectedBefore = true;
      });
    } catch (_) {
      if (generation == _generation) _channel = null;
    }
  }
}

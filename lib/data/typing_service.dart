import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// إشارة "بيكتب" من عضو تاني في نفس المحادثة.
class TypingEvent {
  const TypingEvent({required this.userId, required this.name, required this.at});

  final String userId;
  final String name;
  final DateTime at;
}

/// مؤشر الكتابة: بث مؤقت على قناة الشات، مفيش جدول ومفيش صفوف.
///
/// البث بيتبعت على نفس الـ topic اللي الرسايل بتيجي عليه ('chat:<id>')
/// بحدث اسمه typing. الصلاحية في الداتابيز بتسمح بالحدث ده بس للأعضاء.
class TypingService {
  TypingService({SupabaseClient? client}) : _client = client;

  /// العميل بيتجاب عند أول استخدام مش عند الإنشاء — عشان الشاشة تقدر
  /// تتفتح في اختبار أو قبل تهيئة Supabase من غير ما تقع.
  SupabaseClient? _client;
  SupabaseClient get _db => _client ??= Supabase.instance.client;
  RealtimeChannel? _channel;
  StreamController<TypingEvent>? _controller;
  StreamController<int>? _receipts;
  String? _chatId;

  /// بنسمع إشارات الكتابة في المحادثة دي. الـ stream بيقفل مع dispose.
  Stream<TypingEvent> watch(String chatId) {
    unawaited(dispose());
    try {
      _db; // لو Supabase مش متهيأ، بنرجع stream فاضي بدل ما نقع
    } catch (_) {
      final empty = StreamController<TypingEvent>.broadcast();
      _controller = empty;
      return empty.stream;
    }
    _chatId = chatId;
    final controller = StreamController<TypingEvent>.broadcast();
    _controller = controller;
    final receipts = StreamController<int>.broadcast();
    _receipts = receipts;

    final me = _db.auth.currentUser?.id;
    final channel = _db.channel(
      'chat:$chatId',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel.onBroadcast(event: 'typing', callback: (payload) {
      final inner = payload['payload'];
      final map = inner is Map ? Map<String, dynamic>.from(inner) : payload;
      final uid = map['user_id'] as String?;
      if (uid == null || uid == me) return;
      if (controller.isClosed) return;
      controller.add(TypingEvent(
        userId: uid,
        name: (map['name'] as String?) ?? '',
        at: DateTime.now(),
      ));
    }).onBroadcast(event: 'read_receipt', callback: (payload) {
      // الداتابيز بتبعت {user_id, chat_id, last_read_seq} لما حد يقرأ.
      final inner = payload['payload'];
      final map = inner is Map ? Map<String, dynamic>.from(inner) : payload;
      final uid = map['user_id'] as String?;
      if (uid == null || uid == me) return;
      final seq = (map['last_read_seq'] as num?)?.toInt() ?? 0;
      if (seq <= 0 || receipts.isClosed) return;
      receipts.add(seq);
    }).subscribe();

    _channel = channel;
    return controller.stream;
  }

  /// إشارات القراءة الجاية من الداتابيز (رقم آخر رسالة قرأها الطرف التاني).
  /// ده أسرع من السؤال الدوري: العلامة بتتحول سماوي في نفس اللحظة.
  Stream<int> get receipts => _receipts?.stream ?? const Stream<int>.empty();

  /// بنبعت "بيكتب". أي فشل بيتجاهل بهدوء — المؤشر مش مستاهل رسالة خطأ.
  Future<void> send() async {
    final channel = _channel;
    final chatId = _chatId;
    if (channel == null || chatId == null) return;
    final me = _db.auth.currentUser;
    if (me == null) return;
    try {
      await channel.sendBroadcastMessage(
        event: 'typing',
        payload: {'user_id': me.id},
      );
    } catch (_) {
      // مفيش صلاحية (الترحيل لسه ما اتطبقش) أو نت وقع — بنكمل عادي
    }
  }

  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) {
      await controller.close();
    }
    final receipts = _receipts;
    _receipts = null;
    if (receipts != null && !receipts.isClosed) {
      await receipts.close();
    }
    final channel = _channel;
    _channel = null;
    _chatId = null;
    if (channel != null) {
      try {
        await _db.removeChannel(channel);
      } catch (_) {}
    }
  }
}

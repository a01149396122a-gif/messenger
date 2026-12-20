import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// رسالة مستنية النت — متخزنة على الجهاز لحد ما تتبعت.
///
/// الـ clientMsgId هو المفتاح: السيرفر عنده فهرس فريد عليه، فإعادة
/// المحاولة بنفس الـ id مش بتعمل نسخة تانية أبدًا.
class OutboxItem {
  const OutboxItem({
    required this.clientMsgId,
    required this.chatId,
    required this.text,
    required this.createdAt,
    this.type = 'text',
    this.replyTo,
    this.metadata,
    this.kind = 'send',
    this.messageId,
  });

  /// 'send' رسالة جديدة، 'edit' تعديل على رسالة موجودة.
  ///
  /// التعديل بيدخل الطابور كمان: لو كتبت تعديل وانت مش واصل، بيتحفظ
  /// وبيتحاول تاني بدل ما يضيع في السكوت.

  final String clientMsgId;
  final String chatId;
  final String text;
  final String type;
  final DateTime createdAt;
  final String? replyTo;
  final Map<String, dynamic>? metadata;
  final String kind;

  /// للـ edit بس: الرسالة اللي بنعدّلها.
  final String? messageId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'client_msg_id': clientMsgId,
        'chat_id': chatId,
        'text': text,
        'type': type,
        'created_at': createdAt.toIso8601String(),
        'kind': kind,
        if (replyTo != null) 'reply_to': replyTo,
        if (messageId != null) 'message_id': messageId,
        if (metadata != null) 'metadata': metadata,
      };

  static OutboxItem? fromJson(Map<String, dynamic> map) {
    final id = map['client_msg_id'] as String?;
    final chatId = map['chat_id'] as String?;
    if (id == null || chatId == null) return null;
    return OutboxItem(
      clientMsgId: id,
      chatId: chatId,
      text: (map['text'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'text',
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ?? DateTime.now(),
      replyTo: map['reply_to'] as String?,
      kind: (map['kind'] as String?) ?? 'send',
      messageId: map['message_id'] as String?,
      metadata: map['metadata'] is Map
          ? Map<String, dynamic>.from(map['metadata'] as Map)
          : null,
    );
  }
}

/// طابور الرسايل اللي مستنية النت.
///
/// ملف JSON واحد صغير في مجلد التطبيق. مش بنستخدم قاعدة بيانات محلية
/// لأن الطابور بيفضل فاضي في الطبيعي، ومفيش استعلام محتاج فهرسة —
/// والحجم ده كله بيتقرا في الذاكرة في لحظة.
class Outbox {
  Outbox._();

  static final Outbox instance = Outbox._();

  List<OutboxItem> _items = <OutboxItem>[];
  bool _loaded = false;
  File? _file;
  Future<void> _writeLock = Future<void>.value();

  /// أقصى عدد رسايل مستنية — حماية من طابور بيكبر للأبد لو الجهاز
  /// قعد أسبوع من غير نت.
  static const int _maxItems = 200;

  Future<File> _resolveFile() async {
    final existing = _file;
    if (existing != null) return existing;
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/outbox.json');
    _file = file;
    return file;
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = await _resolveFile();
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _items = decoded
          .whereType<Map>()
          .map((m) => OutboxItem.fromJson(Map<String, dynamic>.from(m)))
          .whereType<OutboxItem>()
          .toList();
    } catch (_) {
      // ملف بايظ = نبدأ من جديد، مش نقع
      _items = <OutboxItem>[];
    }
  }

  Future<void> _flushToDisk() async {
    final snapshot = List<OutboxItem>.from(_items);
    _writeLock = _writeLock.then((_) async {
      try {
        final file = await _resolveFile();
        await file.writeAsString(
          jsonEncode(snapshot.map((e) => e.toJson()).toList()),
          flush: true,
        );
      } catch (_) {
        // لو الكتابة فشلت، الرسالة لسه في الذاكرة والمحاولة الجاية
        // هتكتب تاني
      }
    });
    await _writeLock;
  }

  Future<void> enqueue(OutboxItem item) async {
    await load();
    if (_items.any((e) => e.clientMsgId == item.clientMsgId)) return;
    _items.add(item);
    if (_items.length > _maxItems) {
      _items = _items.sublist(_items.length - _maxItems);
    }
    await _flushToDisk();
  }

  Future<void> remove(String clientMsgId) async {
    await load();
    final before = _items.length;
    _items.removeWhere((e) => e.clientMsgId == clientMsgId);
    if (_items.length != before) await _flushToDisk();
  }

  Future<List<OutboxItem>> all() async {
    await load();
    return List<OutboxItem>.unmodifiable(_items);
  }

  Future<List<OutboxItem>> forChat(String chatId) async {
    await load();
    return _items.where((e) => e.chatId == chatId).toList();
  }

  Future<int> get count async {
    await load();
    return _items.length;
  }
}

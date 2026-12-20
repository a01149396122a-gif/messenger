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
    this.localPath,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lostFile = false,
    this.tooLarge = false,
  });

  /// 'send' رسالة جديدة، 'edit' تعديل على رسالة موجودة.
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

  /// مسار الملف على الجهاز (صور/فويس/ملفات مستنية النت).
  ///
  /// من غيره: صورة تفشل في نص الرفع كانت بتضيع خالص، لأن الملف المؤقت
  /// بيتشال لما التطبيق يتقفل.
  final String? localPath;

  /// عدد المحاولات — بيه بنحسب التراجع الأسي.
  final int attempts;

  /// مش بنحاول قبل الوقت ده (باك أوف).
  final DateTime? nextAttemptAt;

  /// الملف أكبر من حد الباكت.
  ///
  /// فشل دائم: إعادة المحاولة بنفس الملف هتفشل بنفس الشكل كل مرة، فالعنصر
  /// بيفضل في الطابور للعرض بس ومش بيتحاول تاني.
  final bool tooLarge;

  /// الملف اللي كان في الطابور مش موجود على الجهاز.
  ///
  /// العنصر بيفضل في الطابور لحد ما المستخدم يشيله — السقوط الصامت معناه
  /// إن المستخدم فاكر إن الصورة اتبعتت وهي ضاعت.
  final bool lostFile;

  OutboxItem withAttempt({required int attempts, required DateTime nextAttemptAt}) =>
      OutboxItem(
        clientMsgId: clientMsgId,
        chatId: chatId,
        text: text,
        createdAt: createdAt,
        type: type,
        replyTo: replyTo,
        metadata: metadata,
        kind: kind,
        messageId: messageId,
        localPath: localPath,
        attempts: attempts,
        nextAttemptAt: nextAttemptAt,
        lostFile: lostFile,
        tooLarge: tooLarge,
      );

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
        if (localPath != null) 'local_path': localPath,
        if (attempts > 0) 'attempts': attempts,
        if (nextAttemptAt != null)
          'next_attempt_at': nextAttemptAt!.toIso8601String(),
        if (lostFile) 'lost_file': true,
        if (tooLarge) 'too_large': true,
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
      localPath: map['local_path'] as String?,
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
      nextAttemptAt: map['next_attempt_at'] is String
          ? DateTime.tryParse(map['next_attempt_at'] as String)
          : null,
      lostFile: map['lost_file'] == true,
      tooLarge: map['too_large'] == true,
    );
  }
}

/// طابور الرسايل اللي مستنية النت.
///
/// ملف JSON واحد صغير لكل مستخدم (`outbox_<uid>.json`). مش بنستخدم قاعدة
/// بيانات محلية لأن الطابور بيفضل فاضي في الطبيعي، ومفيش استعلام محتاج
/// فهرسة — والحجم ده كله بيتقرا في الذاكرة في لحظة.
///
/// الكتابة ذرّية: ملف مؤقت + rename، عشان لو العملية اتقتلت في نص الكتابة
/// ما يبقاش عندنا ملف نصه مقطوع (وده كان بيضيّع رسايل مستنية).
class Outbox {
  Outbox._();

  static final Outbox instance = Outbox._();

  List<OutboxItem> _items = <OutboxItem>[];
  bool _loaded = false;
  String? _uid;
  File? _file;
  Future<void> _writeLock = Future<void>.value();
  Future<void> _opLock = Future<void>.value();

  /// أقصى عدد رسايل مستنية — حماية من طابور بيكبر للأبد لو الجهاز
  /// قعد أسبوع من غير نت.
  static const int _maxItems = 200;

  /// بيتنادى عند تسجيل الدخول/الخروج. تغيير المستخدم بيفرّغ الذاكرة
  /// عشان حساب تاني ما يبعتش طابور الأول.
  Future<void> useUser(String? uid) async {
    if (_uid == uid) return;
    _uid = uid;
    _file = null;
    _loaded = false;
    _items = <OutboxItem>[];
    if (uid != null) await load();
  }

  Future<File> _resolveFile() async {
    final existing = _file;
    if (existing != null) return existing;
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/outbox_${_uid ?? 'anon'}.json');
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

  /// كتابة ذرّية: بنكتب ملف مؤقت وبعدين بنعمل rename عليه.
  Future<void> _flushToDisk() async {
    final snapshot = List<OutboxItem>.from(_items);
    _writeLock = _writeLock.then((_) async {
      try {
        final file = await _resolveFile();
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(
          jsonEncode(snapshot.map((e) => e.toJson()).toList()),
          flush: true,
        );
        await tmp.rename(file.path);
      } catch (_) {
        // لو الكتابة فشلت، الرسالة لسه في الذاكرة والمحاولة الجاية هتكتب تاني
      }
    });
    await _writeLock;
  }

  /// كل العمليات بتتصفّ: enqueue و remove مش بيتنافسوا على نفس الليستة.
  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opLock = _opLock.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> enqueue(OutboxItem item) => _serialize(() async {
        await load();
        if (_items.any((e) => e.clientMsgId == item.clientMsgId)) return;
        _items.add(item);
        if (_items.length > _maxItems) {
          _items = _items.sublist(_items.length - _maxItems);
        }
        await _flushToDisk();
      });

  Future<void> remove(String clientMsgId) => _serialize(() async {
        await load();
        final before = _items.length;
        _items.removeWhere((e) => e.clientMsgId == clientMsgId);
        if (_items.length != before) await _flushToDisk();
      });

  /// بيأجّل محاولة عنصر بعد فشل، مع تراجع أسي.
  Future<void> postpone(
    String clientMsgId, {
    required int attempts,
    required DateTime nextAttemptAt,
  }) =>
      _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        _items[index] = _items[index].withAttempt(
          attempts: attempts,
          nextAttemptAt: nextAttemptAt,
        );
        await _flushToDisk();
      });

  /// بيعلم العنصر إن ملفه ضاع — من غير ما يتشال.
  Future<void> markLostFile(String clientMsgId) => _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        final item = _items[index];
        _items[index] = OutboxItem(
          clientMsgId: item.clientMsgId,
          chatId: item.chatId,
          text: item.text,
          createdAt: item.createdAt,
          type: item.type,
          replyTo: item.replyTo,
          metadata: item.metadata,
          kind: item.kind,
          messageId: item.messageId,
          localPath: item.localPath,
          attempts: item.attempts,
          nextAttemptAt: item.nextAttemptAt,
          lostFile: true,
          tooLarge: item.tooLarge,
        );
        await _flushToDisk();
      });

  /// بيعلم العنصر إن ملفه أكبر من الحد — فشل دائم، مش هيتبعت أبداً.
  ///
  /// من غير كده العنصر بيفضل يرجع بباك أوف كل شوية ويستهلك بطارية وداتا
  /// على محاولة معروفة النتيجة.
  Future<void> markTooLarge(String clientMsgId) => _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        final item = _items[index];
        _items[index] = OutboxItem(
          clientMsgId: item.clientMsgId,
          chatId: item.chatId,
          text: item.text,
          createdAt: item.createdAt,
          type: item.type,
          replyTo: item.replyTo,
          metadata: item.metadata,
          kind: item.kind,
          messageId: item.messageId,
          localPath: item.localPath,
          attempts: item.attempts,
          nextAttemptAt: item.nextAttemptAt,
          lostFile: item.lostFile,
          tooLarge: true,
        );
        await _flushToDisk();
      });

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

  /// تسجيل الخروج: الطابور بتاع المستخدم ده بيتشال من الذاكرة والقرص.
  Future<void> clearAll() async {
    _items = <OutboxItem>[];
    try {
      final file = await _resolveFile();
      if (await file.exists()) await file.delete();
    } catch (_) {
      // مفيش ملف
    }
    _loaded = true;
  }
}

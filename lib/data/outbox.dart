import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مكان تخزين الطابور.
///
/// على الموبايل: ملف JSON على الجهاز. على الويب: SharedPreferences
/// (localStorage) — لأن `dart:io` و`path_provider` مش موجودين في المتصفح،
/// وكانت الكتابة بترمي والخطأ بيتبلع، فالطابور كان بيعيش في الذاكرة بس
/// وبيضيع مع أول reload أو قفل تاب.
abstract class OutboxStore {
  Future<String?> read();
  Future<void> write(String data);
  Future<void> clear();

  /// بتنقل المحتوى الحالي جانبًا بدل ما تمسحه.
  ///
  /// بتتنادى لما القراءة تفشل أو المحتوى يطلع بايظ: الطابور بيرجع يشتغل
  /// فاضي، والملف القديم بيفضل موجود للمراجعة (بدل ما أول كتابة تمسحه).
  Future<void> quarantine();
}

/// تخزين على المتصفح (localStorage تحت الغطا).
class OutboxPrefsStore implements OutboxStore {
  OutboxPrefsStore(this.key);

  final String key;

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<String?> read() async => (await _prefs).getString(key);

  @override
  Future<void> write(String data) async {
    final ok = await (await _prefs).setString(key, data);
    // بنرمي بدل ما نبلع: اللي بينادي بيسجّل الفشل، ومفيش رسالة بتضيع
    // من غير ما حد يعرف.
    if (!ok) throw StateError('outbox: تعذّر حفظ الطابور في المتصفح');
  }

  @override
  Future<void> clear() async => (await _prefs).remove(key);

  @override
  Future<void> quarantine() async {
    final prefs = await _prefs;
    final raw = prefs.getString(key);
    if (raw == null) return;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    // المتصفح ماعندهوش ملفات: بنحط النسخة تحت مفتاح تاني ونشيل الأصلي.
    await prefs.setString('$key.unreadable-$stamp', raw);
    await prefs.remove(key);
  }
}

/// تخزين في ملف على الجهاز — كتابة ذرّية (ملف مؤقت + rename).
class OutboxFileStore implements OutboxStore {
  OutboxFileStore(this.file);

  final File file;

  @override
  Future<String?> read() async {
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String data) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(data, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<void> clear() async {
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> quarantine() async {
    if (!await file.exists()) return;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = '${file.path}.unreadable-$stamp';
    try {
      await file.rename(target);
    } catch (_) {
      // rename ممكن يفشل (ملف مقفول، أو نظام ملفات مختلف): بننسخ ونمسح.
      await file.copy(target);
      await file.delete();
    }
  }
}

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
    this.rejections = 0,
    this.failed = false,
    this.permanentError,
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

  /// عدد المرات اللي السيرفر رفض فيها العنصر (مش فشل شبكة).
  /// بعد [Outbox.maxRejections] بيبقى failed ومش بيتحاول لوحده تاني.
  final int rejections;

  /// السيرفر رفض العنصر نهائيًا (صلاحيات، محادثة اتشالت...). مش بيتبعت
  /// تلقائيًا تاني؛ المستخدم بيدوس "حاول تاني".
  final bool failed;

  /// سبب فشل الرفع الدائم بالعربي (مساحة التخزين خلصت، الملف كبير...).
  ///
  /// الفرق عن [tooLarge] إنه نص جاهز للعرض: الرفع ممكن يفشل لسبب دائم
  /// غير الحجم، والمستخدم لازم يشوف السبب الحقيقي مش «مفيش نت».
  final String? permanentError;

  /// الملف اللي كان في الطابور مش موجود على الجهاز.
  ///
  /// العنصر بيفضل في الطابور لحد ما المستخدم يشيله — السقوط الصامت معناه
  /// إن المستخدم فاكر إن الصورة اتبعتت وهي ضاعت.
  final bool lostFile;

  /// هل وقته جه إننا نحاول نبعته دلوقتي؟
  ///
  /// فيه استثناء واحد مقصود: تأجيل أبعد من [Outbox.clockSkewTolerance]
  /// مستحيل يكون حقيقي (أقصى باك أوف ١٠ دقايق)، فمعناه إن ساعة الجهاز
  /// اتغيرت لورا بعد ما التأجيل اتكتب. من غير الاستثناء ده، ساعة اتظبطت
  /// غلط كانت بتخلي الرسالة تستنى ساعات من غير أي سبب.
  bool isDue(DateTime now) {
    final next = nextAttemptAt;
    if (next == null) return true;
    if (!next.isAfter(now)) return true;
    return next.isAfter(now.add(Outbox.clockSkewTolerance));
  }

  OutboxItem withAttempt({
    required int attempts,
    required DateTime nextAttemptAt,
    int? rejections,
    bool? failed,
  }) =>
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
        rejections: rejections ?? this.rejections,
        failed: failed ?? this.failed,
        permanentError: permanentError,
      );

  /// نسخة "محاولة من الأول" بعد ما المستخدم يدوس حاول تاني.
  OutboxItem resetForRetry() => OutboxItem(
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
        attempts: 0,
        lostFile: lostFile,
        tooLarge: tooLarge,
        permanentError: null,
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
        if (rejections > 0) 'rejections': rejections,
        if (failed) 'failed': true,
        if (permanentError != null) 'permanent_error': permanentError,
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
      rejections: (map['rejections'] as num?)?.toInt() ?? 0,
      failed: map['failed'] == true,
      permanentError: map['permanent_error'] as String?,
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
  OutboxStore? _store;
  Future<void> _writeLock = Future<void>.value();
  Future<void> _opLock = Future<void>.value();

  /// آخر خطأ في الكتابة على الجهاز (مساحة خلصت مثلًا)، أو null.
  ///
  /// بيتقرأ في الشات عشان يقول للمستخدم إن الرسالة ما اتحفظتش فعلًا، بدل
  /// «هتتبعت لما النت يرجع» وهي مش محفوظة أصلًا.
  String? _lastWriteError;

  String? get lastWriteError => _lastWriteError;

  /// أقصى عدد رسايل مستنية — حماية من طابور بيكبر للأبد لو الجهاز
  /// قعد أسبوع من غير نت.
  static const int _maxItems = 200;

  /// عدد مرات الرفض من السيرفر بعدها العنصر بيبقى failed ومش بيتحاول
  /// لوحده تاني (المستخدم بيدوس "حاول تاني").
  static const int maxRejections = 3;

  /// أقصى تأجيل حقيقي ممكن (الباك أوف بيقف عند ١٠ دقايق).
  ///
  /// أي تأجيل أبعد من كده مش من الشغل ده — ساعة الجهاز اتغيرت. بنستخدمه
  /// عشان نتجاهل التأجيل ونحاول بدل ما نستنى ساعات.
  static const Duration clockSkewTolerance = Duration(hours: 1); // design-lint: ok (حدّ انحراف ساعة، مش حركة)

  /// بيتنادى عند تسجيل الدخول/الخروج. تغيير المستخدم بيفرّغ الذاكرة
  /// عشان حساب تاني ما يبعتش طابور الأول.
  Future<void> useUser(String? uid) async {
    if (_uid == uid) return;
    _uid = uid;
    _store = null;
    _loaded = false;
    _items = <OutboxItem>[];
    if (uid != null) await load();
  }

  /// للاختبارات بس: مكان تخزين بديل (في الذاكرة أو Prefs) من غير
  /// `path_provider` اللي بيقع في بيئة الاختبار.
  @visibleForTesting
  void useStoreForTest(OutboxStore? store) {
    _store = store;
    _loaded = false;
    _items = <OutboxItem>[];
    // الأقفال اللي بتتسلسل عليها العمليات بتتبني في زون معيّن؛ في
    // الاختبارات الزون بيتغيّر بين الاختبارات، فبنبدأ من جديد.
    _opLock = Future<void>.value();
    _writeLock = Future<void>.value();
  }

  String get _storageKey => 'outbox_v1_${_uid ?? 'anon'}';// design-lint: ok

  Future<OutboxStore> _resolveStore() async {
    final existing = _store;
    if (existing != null) return existing;
    if (kIsWeb) {
      final store = OutboxPrefsStore(_storageKey);
      _store = store;
      return store;
    }
    final dir = await getApplicationDocumentsDirectory();
    final store = OutboxFileStore(File('${dir.path}/$_storageKey.json'));
    _store = store;
    return store;
  }

  Future<void> load() async {
    if (_loaded) return;
    String? raw;
    try {
      raw = await (await _resolveStore()).read();
    } catch (_) {
      // قراءة فشلت — مش بالضرورة إن المحتوى بايظ (ملف مقفول، قرص مشغول).
      // بننقل الملف جانبًا بدل ما نمسحه: الطابور يشتغل فاضي، والبيانات
      // القديمة تفضل موجودة للمراجعة.
      await _quarantine();
      _loaded = true;
      _items = <OutboxItem>[];
      return;
    }
    _loaded = true;
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('outbox: not a list');
      _items = decoded
          .whereType<Map>()
          .map((m) => OutboxItem.fromJson(Map<String, dynamic>.from(m)))
          .whereType<OutboxItem>()
          .toList();
    } catch (_) {
      // محتوى بايظ: نفس المعاملة — ننقله جانبًا بدل ما نمسحه في أول كتابة.
      await _quarantine();
      _items = <OutboxItem>[];
    }
  }

  /// بتنقل محتوى الطابور الحالي لاسم تاني (`.unreadable-<timestamp>`) عشان
  /// ما يتمسحش، وبتسيب التطبيق يكمّل بطابور فاضي.
  Future<void> _quarantine() async {
    try {
      await (await _resolveStore()).quarantine();
    } catch (_) {
      // لو حتى النقل فشل: التطبيق بيكمل شغله، ومفيش حاجة تانية في اليد.
    }
  }

  /// كتابة ذرّية: بنكتب ملف مؤقت وبعدين بنعمل rename عليه.
  ///
  /// بترجع `false` لو الكتابة فشلت (مساحة خلصت مثلًا). من غير ما نرجع
  /// الفشل، الرسالة كانت بتفضل في الذاكرة بس والمستخدم فاكرها محفوظة،
  /// وأول قفل للتطبيق بتضيع في صمت.
  Future<bool> _flushToDisk() async {
    final snapshot = List<OutboxItem>.from(_items);
    var ok = true;
    _writeLock = _writeLock.then((_) async {
      try {
        final store = await _resolveStore();
        await store.write(jsonEncode(snapshot.map((e) => e.toJson()).toList()));
        _lastWriteError = null;
      } catch (e) {
        // لو الكتابة فشلت، الرسالة لسه في الذاكرة والمحاولة الجاية هتكتب تاني
        ok = false;
        _lastWriteError = e.toString();
      }
    });
    await _writeLock;
    return ok;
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

  /// بيرجّع false لو الطابور مليان. **مش** بنشيل أقدم رسالة عشان نحط
  /// الجديدة: الرسالة القديمة كانت هتضيع من غير ما المستخدم يعرف.
  Future<bool> enqueue(OutboxItem item) => _serialize(() async {
        await load();
        if (_items.any((e) => e.clientMsgId == item.clientMsgId)) return true;
        if (_items.length >= _maxItems) return false;
        _items.add(item);
        final saved = await _flushToDisk();
        if (!saved) {
          // مش قادرين نحفظها: منسيبش العنصر في الذاكرة كأنه محفوظ (كان
          // هيضيع أول قفل للتطبيق من غير ما حد يعرف). بنشيله ونرجّع false
          // عشان اللي بينادي يقول للمستخدم الحقيقة.
          _items.removeWhere((e) => e.clientMsgId == item.clientMsgId);
          return false;
        }
        return true;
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
    int? rejections,
  }) =>
      _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        _items[index] = _items[index].withAttempt(
          attempts: attempts,
          nextAttemptAt: nextAttemptAt,
          rejections: rejections,
        );
        await _flushToDisk();
      });

  /// بيعلم العنصر إن السيرفر رفضه نهائيًا: مش بيتحاول لوحده تاني،
  /// والشات بيعرضه بزر "حاول تاني".
  Future<void> fail(String clientMsgId, {required int rejections}) =>
      _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        _items[index] = _items[index].withAttempt(
          attempts: _items[index].attempts,
          nextAttemptAt: DateTime.now(),
          rejections: rejections,
          failed: true,
        );
        await _flushToDisk();
      });

  /// بيرجّع العناصر المرفوضة في المحادثة دي للمحاولة من الأول.
  Future<int> retryFailed(String chatId) => _serialize(() async {
        await load();
        var count = 0;
        for (var i = 0; i < _items.length; i++) {
          if (_items[i].chatId != chatId || !_items[i].failed) continue;
          _items[i] = _items[i].resetForRetry();
          count++;
        }
        if (count > 0) await _flushToDisk();
        return count;
      });

  /// بيعلم العنصر إن ملفه ضاع — من غير ما يتشال.
  Future<void> markLostFile(String clientMsgId) => _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        final item = _items[index];
        // متعلم عليه خلاص: مفيش داعي نعيد بناء العنصر ونكتب الملف تاني كل
        // مرة حد يسأل (كل دورة تفريغ كانت بتعمل كتابة قرص للعناصر دي).
        if (item.lostFile) return;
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
  /// فشل رفع دائم برسالة عربية للعرض (مساحة التخزين خلصت مثلًا).
  ///
  /// مش بيحاول تاني لوحده: نفس الملف هيفشل بنفس السبب، والمحاولة
  /// المتكررة بتاكل بطارية وداتا.
  Future<void> markPermanent(String clientMsgId, String message) =>
      _serialize(() async {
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
          nextAttemptAt: null,
          lostFile: item.lostFile,
          tooLarge: item.tooLarge,
          rejections: item.rejections,
          failed: true,
          permanentError: message,
        );
        await _flushToDisk();
      });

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

  /// بيصفّر الباك أوف لعناصر المحادثة دي عشان المحاولة اليدوية تبقى
  /// محاولة فعلية، مش "لسه بدري" من غير أي حاجة تحصل.
  Future<int> makeDue(String chatId) => _serialize(() async {
        await load();
        var count = 0;
        for (var i = 0; i < _items.length; i++) {
          final item = _items[i];
          if (item.chatId != chatId || item.failed || item.tooLarge) continue;
          if (item.nextAttemptAt == null) continue;
          _items[i] = item.withAttempt(
            attempts: item.attempts,
            nextAttemptAt: DateTime.now(),
          );
          count++;
        }
        if (count > 0) await _flushToDisk();
        return count;
      });

  /// بيصفّر الباك أوف لكل العناصر (بعد رجوع الشبكة أو الاشتراك الحيّ).
  ///
  /// الباك أوف بيوصل ١٠ دقايق بعد انقطاع طويل. من غير التصفير ده، الرسالة
  /// بتفضل مستنية لحد ما الباك أوف يخلص حتى لو النت رجع بعد ثانية.
  Future<int> makeAllDue() => _serialize(() async {
        await load();
        var count = 0;
        for (var i = 0; i < _items.length; i++) {
          final item = _items[i];
          if (item.failed || item.tooLarge || item.nextAttemptAt == null) {
            continue;
          }
          _items[i] = item.withAttempt(
            attempts: item.attempts,
            nextAttemptAt: DateTime.now(),
          );
          count++;
        }
        if (count > 0) await _flushToDisk();
        return count;
      });

  /// تسجيل الخروج: الطابور بتاع المستخدم ده بيتشال من الذاكرة والقرص.
  Future<void> clearAll() async {
    _items = <OutboxItem>[];
    try {
      await (await _resolveStore()).clear();
    } catch (_) {
      // مفيش ملف
    }
    _loaded = true;
  }
}

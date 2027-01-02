import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crash_reporting.dart';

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
    //
    // الشرط على نتيجة الحجز: `setString` بترجع false لو الكوتا خلصت. قبل
    // كده كنا بنشيل الأصل على أي حال، فلو الحجز فشل البيانات تروح خلاص
    // (لا نسخة ولا أصل). الأهون إننا نسيب الأصل زي ما هو ونقول بصراحة
    // إننا مش قادرين ننقله.
    final saved =
        await prefs.setString('$key.unreadable-$stamp', raw);
    if (!saved) throw StateError('outbox: تعذّر نقل الطابور التالف جانبًا');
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
      // بنمسح الأصل بس بعد ما نتأكد إن النسخة اتحفظت وطوله نفس الطول —
      // نسخة ناقصة + مسح = ضياع كامل.
      final copy = await file.copy(target);
      final int targetLen = await copy.length();
      final int sourceLen = await file.length();
      if (targetLen != sourceLen || targetLen == 0) {
        throw StateError('outbox: النسخة الجانبية ناقصة — الأصل ما اتمسحش');
      }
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

  /// نسخة معدّلة من العنصر.
  ///
  /// الحقول اللي بتقبل null ([replyTo]، [metadata]، [messageId]،
  /// [localPath]، [nextAttemptAt]، [permanentError]) بتفرّق بين «سيبها زي
  /// ما هي» و«خليها null» عن طريق [_keep].
  ///
  /// ليه: markLostFile وmarkTooLarge وmarkPermanent كانوا بيعيدوا بناء
  /// العنصر بإيدهم وينسوا [rejections] و[tooLarge] و[failed]
  /// و[permanentError] — يعني عنصر اتعلم إنه مرفوض كان بيرجع عدّاد رفضه
  /// صفر، وعنصر «الملف كبير» كان ممكن يتعاد. النسخة المعدّلة دي بتحافظ
  /// على كل حقل مش بنغيّره.
  static const Object _keep = Object();

  OutboxItem copyWith({
    String? clientMsgId,
    String? chatId,
    String? text,
    String? type,
    DateTime? createdAt,
    Object? replyTo = _keep,
    Object? metadata = _keep,
    String? kind,
    Object? messageId = _keep,
    Object? localPath = _keep,
    int? attempts,
    Object? nextAttemptAt = _keep,
    bool? lostFile,
    bool? tooLarge,
    int? rejections,
    bool? failed,
    Object? permanentError = _keep,
  }) =>
      OutboxItem(
        clientMsgId: clientMsgId ?? this.clientMsgId,
        chatId: chatId ?? this.chatId,
        text: text ?? this.text,
        createdAt: createdAt ?? this.createdAt,
        type: type ?? this.type,
        replyTo: identical(replyTo, _keep) ? this.replyTo : replyTo as String?,
        metadata: identical(metadata, _keep)
            ? this.metadata
            : metadata as Map<String, dynamic>?,
        kind: kind ?? this.kind,
        messageId:
            identical(messageId, _keep) ? this.messageId : messageId as String?,
        localPath:
            identical(localPath, _keep) ? this.localPath : localPath as String?,
        attempts: attempts ?? this.attempts,
        nextAttemptAt: identical(nextAttemptAt, _keep)
            ? this.nextAttemptAt
            : nextAttemptAt as DateTime?,
        lostFile: lostFile ?? this.lostFile,
        tooLarge: tooLarge ?? this.tooLarge,
        rejections: rejections ?? this.rejections,
        failed: failed ?? this.failed,
        permanentError: identical(permanentError, _keep)
            ? this.permanentError
            : permanentError as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'client_msg_id': clientMsgId,
        'chat_id': chatId,
        'text': text,
        'type': type,
        // UTC: التواريخ المحلية بتتكتب من غير offset، فتغيير التوقيت
        // (صيفي أو سفر) كان بيزقّ الباك أوف ساعة لورا أو لقدام.
        'created_at': createdAt.toUtc().toIso8601String(),
        'kind': kind,
        if (replyTo != null) 'reply_to': replyTo,
        if (messageId != null) 'message_id': messageId,
        if (metadata != null) 'metadata': metadata,
        if (localPath != null) 'local_path': localPath,
        if (attempts > 0) 'attempts': attempts,
        if (nextAttemptAt != null)
          'next_attempt_at': nextAttemptAt!.toUtc().toIso8601String(),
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
      createdAt:
          DateTime.tryParse((map['created_at'] as String?) ?? '')?.toLocal() ??
              DateTime.now(),
      replyTo: map['reply_to'] as String?,
      kind: (map['kind'] as String?) ?? 'send',
      messageId: map['message_id'] as String?,
      metadata: map['metadata'] is Map
          ? Map<String, dynamic>.from(map['metadata'] as Map)
          : null,
      localPath: map['local_path'] as String?,
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
      nextAttemptAt: map['next_attempt_at'] is String
          ? DateTime.tryParse(map['next_attempt_at'] as String)?.toLocal()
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

  /// القراءة فشلت فشل عابر: ممنوع نكتب على الملف لحد ما قراءة تنجح.
  ///
  /// الكتابة في الحالة دي معناها إن الليستة اللي في الذاكرة (فاضية أو
  /// ناقصة) هتحل محل الملف اللي فيه الرسايل المستنية.
  bool _writesBlocked = false;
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

  /// رقم الجلسة: بيزيد كل مرة المستخدم يتغير أو الطابور يتفضّى.
  ///
  /// كل عملية بتاخد الرقم ده قبل أول await وبتقارنه بعده. من غيره،
  /// عملية قراءة أو كتابة بدأت لحساب وخلصت بعد تسجيل خروج حساب تاني
  /// كانت بتكتب طابور الأول في ملف التاني (أو بترجّع ملف اتمسح).
  int _userEpoch = 0;

  /// رقم الجلسة الحالي — التفريغ بيقارن بيه جوه الحلقة.
  int get userEpoch => _userEpoch;

  /// المستخدم اللي الطابور بتاعه دلوقتي.
  String? get uid => _uid;

  /// أقصى عدد رسايل مستنية — حماية من طابور بيكبر للأبد لو الجهاز
  /// قعد أسبوع من غير نت.
  ///
  /// كان ٢٠٠، وده كان بيسيب رسايل برّه الطابور في أي دفعة كتابة سريعة:
  /// حد السيرفر ٣٠ رسالة/دقيقة، فـ٢٠٠ رسالة = ٧ دقايق كتابة بس. اللي
  /// بيترفض بعد كده مش بيتخزن، والفشل اللي بعده بيبقى في الذاكرة لوحده
  /// ويضيع مع أول قفل للتطبيق. ٢٠٠٠ رسالة نصية ≈ ١.٥ ميجا في أسوأ حالة،
  /// وده رقم آمن على الموبايل والويب.
  static const int _maxItems = 2000;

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
    _userEpoch++;
    _uid = uid;
    _store = null;
    _loaded = false;
    _writesBlocked = false;
    _items = <OutboxItem>[];
    if (uid != null) {
      await load();
      // ملفات `outbox_media/<uid>` اللي مش في الطابور: الرسالة اتبعتت أو
      // اتشالت والتطبيق قفل قبل ما الملف يتمسح. التنضيف بعد التحميل
      // بالظبط — قبله مفيش طريقة نعرف إيه اللي لسه مستني.
      unawaited(sweepOrphanMedia());
    }
  }

  /// مجلد ملفات الطابور للمستخدم الحالي.
  Future<Directory?> _mediaDir() async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return null;
    try {
      final base = await getApplicationSupportDirectory();
      return Directory('${base.path}/outbox_media/$uid');
    } catch (_) {
      return null;
    }
  }

  /// المسارات المحلية اللي الطابور لسه محتاجها.
  Set<String> _liveLocalPaths() {
    final live = <String>{};
    for (final item in _items) {
      for (final key in const <String>['local', 'thumb_local']) {
        final value = item.metadata?[key];
        if (value is String && value.isNotEmpty) live.add(value);
      }
    }
    return live;
  }

  /// بيمسح ملفات الطابور اللي مش في الطابور نفسه.
  ///
  /// القاعدة الأمان أولًا: لو الطابور ما اتحمّلش (قراءة فشلت)، مفيش أي
  /// مسح. ولو ملف لسه مذكور في عنصر موجود، ما يتلمسش — حتى لو الطابور
  /// بيتحمّل دلوقتي.
  Future<int> sweepOrphanMedia() async {
    if (!_loaded) return 0;
    final dir = await _mediaDir();
    if (dir == null) return 0;
    final live = _liveLocalPaths();
    var removed = 0;
    try {
      if (!await dir.exists()) return 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        if (live.contains(entity.path)) continue;
        try {
          await entity.delete();
          removed++;
        } catch (_) {
          // مقفول أو مستخدم: المرة الجاية
        }
      }
    } catch (_) {
      // مفيش مجلد أو مش مقروء: مفيش حاجة تتعمل
    }
    return removed;
  }

  /// للاختبارات بس: مكان تخزين بديل (في الذاكرة أو Prefs) من غير
  /// `path_provider` اللي بيقع في بيئة الاختبار.
  @visibleForTesting
  void useStoreForTest(OutboxStore? store) {
    _userEpoch++;
    _store = store;
    _loaded = false;
    _writesBlocked = false;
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
    final epoch = _userEpoch;
    if (kIsWeb) {
      final store = OutboxPrefsStore(_storageKey);
      _store = store;
      return store;
    }
    final dir = await getApplicationDocumentsDirectory();
    final store = OutboxFileStore(File('${dir.path}/$_storageKey.json'));
    // الحساب اتغير في نص التحضير: المفتاح اتحسب بعد الـawait فالمسار
    // صح، بس مش بنركّبه على الكاش عشان ما يفضلش مربوط بحساب غلط.
    if (epoch == _userEpoch) _store = store;
    return store;
  }

  Future<void> load() async {
    if (_loaded) return;
    final epoch = _userEpoch;
    String? raw;
    try {
      final store = await _resolveStore();
      if (epoch != _userEpoch) return;
      raw = await store.read();
      if (epoch != _userEpoch) return;
    } catch (e, st) {
      if (epoch != _userEpoch) return;
      // مش كل فشل قراءة معناه إن المحتوى بايظ. [FormatException] معناها إن
      // اللي اتقرا مش JSON صالح → نقل جانبي. أي خطأ تاني (ملف مقفول، قرص
      // مشغول، صلاحية مؤقتة) عابر: بنسجّله ونكمّل بطابور فاضي في الذاكرة
      // من غير ما نلمس الملف. قبل كده كان أي خطأ عابر بينقل الملف جانبًا،
      // يعني رسالة مستنية تختفي من الطابور بسبب قرص مشغول لحظة.
      if (e is FormatException) {
        await _quarantine();
        if (epoch != _userEpoch) return;
        _loaded = true;
        _items = <OutboxItem>[];
        return;
      }
      // فشل قراءة عابر (ملف مقفول، قرص مشغول، صلاحية مؤقتة) **مش** معناه
      // إن الطابور فاضي. قبل كده كنا بنعلّم `_loaded` وبنفضّي الذاكرة،
      // وأول `enqueue` بعدها كان بيكتب الليستة الفاضية فوق الملف — يعني
      // كل الرسايل المستنية القديمة اتمسحت في صمت. دلوقتي: `_loaded` بيفضل
      // false (القراءة بتتعاد في النداء اللي بعده) وبنمنع أي كتابة على
      // الملف لحد ما قراءة تنجح.
      CrashReporting.record(e, st, reason: 'outbox:read');
      _writesBlocked = true;
      return;
    }
    if (epoch != _userEpoch) return;
    _loaded = true;
    _writesBlocked = false;
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('outbox: not a list');
      final items = decoded
          .whereType<Map>()
          .map((m) => OutboxItem.fromJson(Map<String, dynamic>.from(m)))
          .whereType<OutboxItem>()
          .toList();
      if (epoch != _userEpoch) return;
      _items = items;
    } catch (e, st) {
      // محتوى بايظ: نفس المعاملة — ننقله جانبًا بدل ما نمسحه في أول كتابة.
      CrashReporting.record(e, st, reason: 'outbox:decode');
      if (epoch != _userEpoch) return;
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
  /// معرّفات اتشالت في الجلسة دي.
  ///
  /// لازمة عشان الدمج: الكتابة بتقرا اللي على القرص وتضمّه، فصف اتشال هنا
  /// (أو اتبعت) مش المفروض يرجع تاني لمجرد إن تاب تاني لسه شايفه.
  final Set<String> _removedIds = <String>{};

  Future<bool> _flushToDisk({bool merge = true}) async {
    if (_writesBlocked) return false;
    final epoch = _userEpoch;
    final snapshot = List<OutboxItem>.from(_items);
    var ok = true;
    _writeLock = _writeLock.then((_) async {
      // الكتابة دي متصفّلة ورا كتابة تانية: ممكن تكون جاهزة للحفظ بعد ما
      // المستخدم اتغير. وقتها المحتوى ده بتاع حساب تاني، ومكانه مش هنا.
      if (epoch != _userEpoch) return;
      try {
        final store = await _resolveStore();
        if (epoch != _userEpoch) return;
        // **قراءة-دمج-كتابة، مش كتابة كاملة.** الطابور مفتاح واحد في
        // التخزين، وكل تاب (أو نافذة) كان بيكتب ليسته فوق ليستة التاني:
        // صفوف تاب تختفي لما تاب تاني يكتب — رسايل بتضيع بلا إشارة.
        final List<OutboxItem> payload =
            merge ? await _mergedWithDisk(store, snapshot) : snapshot;
        if (epoch != _userEpoch) return;
        await store.write(jsonEncode(payload.map((e) => e.toJson()).toList()));
        if (epoch != _userEpoch) return;
        _lastWriteError = null;
        // صفوف جت من تاب تاني: بنضمّها للذاكرة كمان عشان تتصرف من هنا.
        if (merge && payload.length > snapshot.length) {
          final Set<String> live =
              _items.map((OutboxItem e) => e.clientMsgId).toSet();
          for (final OutboxItem row in payload) {
            if (live.contains(row.clientMsgId)) continue;
            if (_removedIds.contains(row.clientMsgId)) continue;
            _items.add(row);
          }
        }
      } catch (e) {
        // لو الكتابة فشلت، الرسالة لسه في الذاكرة والمحاولة الجاية هتكتب تاني
        ok = false;
        _lastWriteError = e.toString();
      }
    });
    await _writeLock;
    return ok;
  }

  /// بيدمج اللي في الذاكرة مع اللي على القرص بالـ`clientMsgId`.
  ///
  /// الأحدث بيكسب: اللي محاولاته أكتر (يعني اتحاول بعده) — وبعدين اللي
  /// معانا هنا. الصفوف اللي اتشالت في الجلسة دي مش بترجع.
  Future<List<OutboxItem>> _mergedWithDisk(
    OutboxStore store,
    List<OutboxItem> mine,
  ) async {
    String? raw;
    try {
      raw = await store.read();
    } catch (_) {
      // مش قادرين نقرا: منكتبش حاجة غلط، والكتابة نفسها هتفشل/تتعاد.
      return mine;
    }
    if (raw == null || raw.trim().isEmpty) return mine;
    final List<OutboxItem> theirs;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return mine;
      theirs = decoded
          .whereType<Map>()
          .map((Map m) => OutboxItem.fromJson(Map<String, dynamic>.from(m)))
          .whereType<OutboxItem>()
          .toList();
    } catch (_) {
      // المحتوى على القرص مش مقروء: منمسحوش ومنكتبش فوقه بليستة ناقصة.
      return mine;
    }
    final Map<String, OutboxItem> byId = <String, OutboxItem>{};
    for (final OutboxItem t in theirs) {
      if (_removedIds.contains(t.clientMsgId)) continue;
      byId[t.clientMsgId] = t;
    }
    for (final OutboxItem m in mine) {
      final OutboxItem? other = byId[m.clientMsgId];
      byId[m.clientMsgId] =
          (other != null && other.attempts > m.attempts) ? other : m;
    }
    final List<OutboxItem> out = byId.values.toList()
      ..sort((OutboxItem a, OutboxItem b) => a.createdAt.compareTo(b.createdAt));
    return out;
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
  Future<bool> enqueue(OutboxItem item, {String? expectedUserId}) =>
      _serialize(() async {
        final epoch = _userEpoch;
        if (expectedUserId != null && _uid != expectedUserId) return false;
        await load();
        if (expectedUserId != null && epoch != _userEpoch) return false;
        if (_items.any((e) => e.clientMsgId == item.clientMsgId)) return true;
        if (_items.length >= _maxItems) return false;
        _items.add(item);
        final saved = await _flushToDisk();
        if (expectedUserId != null && epoch != _userEpoch) return false;
        if (!saved) {
          // مش قادرين نحفظها: منسيبش العنصر في الذاكرة كأنه محفوظ (كان
          // هيضيع أول قفل للتطبيق من غير ما حد يعرف). بنشيله ونرجّع false
          // عشان اللي بينادي يقول للمستخدم الحقيقة.
          _items.removeWhere((e) => e.clientMsgId == item.clientMsgId);
          return false;
        }
        return true;
      });

  /// هل الرسالة دي لسه في الطابور (اتبعتت ولسه ما اتأكدتش)؟
  ///
  /// بيستخدمه مسار الإشعار: رسالة أنا بعتها من الجهاز ده ولسه مستنية
  /// تأكيد السيرفر ممكن ترجع لي في حمولة بوش، ومش صح إنها تعمل إشعار.
  /// بعد التأكيد العنصر بيتشال من الطابور، والفحص الأساسي (`sender_id`
  /// هو نفس المستخدم) هو اللي بيمسك الحالة دي.
  bool hasPending(String clientMsgId) {
    final String id = clientMsgId.trim();
    if (id.isEmpty) return false;
    return _items.any((OutboxItem e) => e.clientMsgId == id);
  }

  /// مهلة صغيرة قبل إعادة محاولة الكتابة اللي فشلت.
  ///
  /// الفشل العابر (قرص مشغول، قفل لحظي على الملف) بيتصلّح بمحاولة تانية
  /// بعد لحظة؛ الفشل المستمر (مساحة خلصت) هيفشل تاني وبيتسجّل في
  /// [lastWriteError].
  static const Duration _writeRetryDelay = Duration(milliseconds: 50); // design-lint: ok (مهلة، مش حركة)

  Future<void> remove(String clientMsgId) => _serialize(() async {
        await load();
        final before = _items.length;
        final removed = _items
            .where((e) => e.clientMsgId == clientMsgId)
            .toList(growable: false);
        _items.removeWhere((e) => e.clientMsgId == clientMsgId);
        if (_items.length == before) return;
        // عشان الدمج ما يرجّعهوش من نسخة تاب تاني.
        _removedIds.add(clientMsgId);
        // الملف المحلي بيتشال بعد الحذف، وبس لو مفيش عنصر تاني في الطابور
        // بيشاور على نفس المسار (نفس الصورة في رسالتين). قبل كده كان
        // بيفضل على الجهاز للأبد بعد ما المستخدم يشيل الرسالة.
        final live = _liveLocalPaths();
        for (final item in removed) {
          for (final key in const <String>['local', 'thumb_local']) {
            final value = item.metadata?[key];
            if (value is! String || value.isEmpty || live.contains(value)) {
              continue;
            }
            try {
              final file = File(value);
              if (await file.exists()) await file.delete();
            } catch (_) {
              // مقفول أو اتمسح خلاص
            }
          }
        }
        if (await _flushToDisk()) return;
        // الكتابة فشلت: العنصر لسه على القرص. من غير المحاولة التانية دي،
        // أول إعادة تشغيل بترجّعه للطابور — ورسالة اتبعت خلاص تتحاول تاني،
        // والرسالة اللي المستخدم شالها بترجع.
        await Future<void>.delayed(_writeRetryDelay);
        await _flushToDisk();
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

  /// هل العنصر ده لسه في الطابور؟
  ///
  /// بيتسأل قبل الإرسال الفعلي: المستخدم ممكن يكون شال الرسالة من الطابور
  /// والرفع لسه شغال، ومن غير السؤال ده كانت بتتبعت برضه بعد ما الحوار
  /// قاله إنها مش هتتبعت.
  Future<bool> contains(String clientMsgId) async {
    await load();
    return _items.any((e) => e.clientMsgId == clientMsgId);
  }

  /// بيرجّع عنصر واحد مرفوض للمحاولة من الأول.
  ///
  /// الرسالة اللي فيها ميديا لازم ترجع الطابور عشان الملف يترفع من جديد؛
  /// الإرسال المباشر بالـmetadata القديمة بيبعت رسالة بلا مسار، فالطرف
  /// التاني يشوف «تعذّر التحميل» للأبد.
  Future<bool> retryOne(String clientMsgId) => _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return false;
        _items[index] = _items[index].resetForRetry();
        await _flushToDisk();
        return true;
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
        _items[index] = item.copyWith(lostFile: true);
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
        _items[index] = item.copyWith(
          nextAttemptAt: null,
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
        _items[index] = item.copyWith(tooLarge: true);
        await _flushToDisk();
      });

  /// بيحدّث [metadata] عنصر موجود من غير ما يلمس باقي حقوله.
  ///
  /// التفريغ بيستخدمه بعد نجاح رفع الملف: المسار المرفوع بيتحفظ في الطابور
  /// فورًا، فلو [sendMessage] وقع بعد رفع ١٥٠ ميجا، المحاولة الجاية بتلاقي
  /// المسار ومش بترفع من الصفر تاني.
  Future<void> updateMetadata(
    String clientMsgId,
    Map<String, dynamic>? metadata,
  ) =>
      _serialize(() async {
        await load();
        final index = _items.indexWhere((e) => e.clientMsgId == clientMsgId);
        if (index < 0) return;
        _items[index] = _items[index].copyWith(metadata: metadata);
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
    // الجلسة بتتغيّر: أي كتابة لسه في السكة بقت لصاحب قديم ومش مطلوب منها
    // ترجّع الملف اللي إحنا بنمسحه دلوقتي.
    final epoch = ++_userEpoch;
    final stale = _liveLocalPaths();
    _items = <OutboxItem>[];
    _removedIds.clear();
    // الخروج من الحساب بيسيب ملفات وسائط على الجهاز: بتتشال مع الطابور،
    // وإلا حساب خرج يفضل مساب وراه صوره في مجلد التطبيق.
    for (final path in stale) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // مقفول: التنضيف بيحصل في الفتحة الجاية
      }
    }
    final known = _store;
    try {
      final store = known ?? await _resolveStore();
      if (epoch != _userEpoch) return;
      await store.clear();
    } catch (_) {
      // مفيش ملف
    }
    if (epoch != _userEpoch) return;
    _loaded = true;
  }
}

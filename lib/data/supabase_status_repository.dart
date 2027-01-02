import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, kReleaseMode;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/errors/failure_kind.dart';
import '../core/errors/safe_call.dart';
import 'offline_error.dart';
import 'chat_repository.dart' show newClientMessageId;
import 'status_media.dart';
import '../domain/models/privacy_settings.dart';
import '../domain/models/status.dart';
import 'status_mute_service.dart';
import 'status_repository.dart';
import 'app_version.dart';
import 'client_log_policy.dart';

/// هل الخطأ معناه «العمود مش موجود»؟ 42703 من Postgres، أو PGRST204 من
/// schema cache بتاع PostgREST. بنستخدمها عشان نشر الحالة يفضل شغال لو
/// الداتابيز اتأخرت في ترقية الأعمدة الجديدة.
bool isUndefinedColumnError(Object error) {
  if (error is PostgrestException) {
    return error.code == '42703' || error.code == 'PGRST204';
  }
  final text = error.toString();
  return text.contains('42703') || text.contains('PGRST204');
}

/// امتداد ملف «حفظ على الجهاز» للحالة: فيديو mp4، صورة jpg، نص txt.
///
/// الفيديو كان بيتحفظ .txt (فرع النص) — العيب ده اتصلح في saveStatus،
/// والدالة دي هي اللي بتحدد الامتداد عشان تتست لوحدها.
String statusSaveExtension(StatusItem item) {
  if (item.isVideo) return 'mp4';
  if (item.isImage) return 'jpg';
  return 'txt';
}

/// التنفيذ الحقيقي على Supabase.
///
/// الصلاحيات مش هنا: كل قرار «مين يشوف حالة مين» في RLS جوه
/// supabase/patch_037_statuses.sql (دالة can_see_status). الطبقة دي بتعمل
/// الاستعلامات بس، فأي خطأ في السياسة بيظهر كصف مش موجود، مش كتسريب.
class SupabaseStatusRepository implements StatusRepository {
  /// عميل HTTP واحد لتنزيلات الحالات (نفس سبب media_cache).
  static final HttpClient _sharedHttp = HttpClient();

  SupabaseStatusRepository({
    SupabaseClient? client,
    StatusMuteService? muteService,
    StatusMedia? statusMedia,
  })  : _client = client,
        _mutes = muteService ?? StatusMuteService(),
        _statusMedia = statusMedia ?? StatusMedia();

  /// الاتنين بيتقروا وقت الاستخدام مش وقت الإنشاء: الشاشة بتعمل الكائن
  /// في initState، ولو Supabase لسه ما اتهيأش (اختبار ودجت) الإنشاء نفسه
  /// ما يفشلش، والفشل بيظهر كخطأ تحميل عادي.
  final SupabaseClient? _client;
  final StatusMuteService _mutes;
  final StatusMedia _statusMedia;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  /// نفس اسم مجلد الحالات في باكت الميديا. الباكت واحد، والمجلد الأول
  /// هو اللي بيفرّق (سياسات التخزين بتتحقق منه).
  static const String mediaFolder = 'status';

  String get _me {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw StateError('not signed in');
    return id;
  }

  /// تشخيص مؤقت لمسار الحالات (شوف [_logStatusDiagnostic]).
  void _logStatusDiagnostic(String message, {bool isError = false}) {
    debugPrint(message);
    // نفس قاعدة [_logReadDiagnostic]: الأخطاء بس، ومفيش كتابة في release.
    if (!ClientLogPolicy.shouldUpload(isError: isError)) return;
    try {
      final uid = _db.auth.currentUser?.id;
      unawaited(_db
          .from('client_error_logs')
          .insert(ClientLogPolicy.row(
            message: message,
            screen: 'statuses_read',
            build: AppVersion.buildNumber,
            isError: isError,
            userId: uid,
          ))
          .then((_) {}, onError: (Object _) {}));
    } catch (_) {
      // التشخيص ما بيكسر القراءة.
    }
  }

  @override
  Future<StatusFeed> loadFeed() async {
    // مفيش فلتر `expires_at` في الاستعلام: سياسة الـRLS على `statuses`
    // بتحدد الشغال بساعة السيرفر (`expires_at > now()`)، وصاحب الحالة
    // بيشوف حالته مهما كان. الفلتر المحلي كان بيقارن بساعة الجهاز، فأي
    // فرق ساعة (جهاز متقدّم أو منطقة زمنية غلط) كان بيرجّع 200 بلا صفوف
    // والحالة المنشورة ما تظهرش. الفلترة الزمنية بتحصل في
    // [buildStatusGroups] على العناصر اللي رجعت.
    List<dynamic> rows;
    try {
      rows = await _db
          .from('statuses')
          .select()
          .order('created_at', ascending: true)
          // من غير مهلة، طلب معلّق بيسيب الشريط والتبويب على سبينر للأبد:
          // المستخدم بيشوف «فاضي» ومفيش خطأ ولا زرار «جرّب تاني». المهلة
          // بتحوّله لفشل عادي بزرار إعادة.
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      // الفشل نفسه جزء من التشخيص: الكود والرسالة بالحرف (RLS، عمود ناقص،
      // 401/403) — من غيرهم «عدد الصفوف» مش بيقول ليه.
      final code = e is PostgrestException ? e.code : null;
      final detail = e is PostgrestException ? e.details : null;
      _logStatusDiagnostic(
          'statuses ERROR code=$code message=$e details=$detail');
      rethrow;
    }

    // تشخيص مؤقت: «نشرت حالة وظهر 201 بس مش بتظهر» — بنسجل عدد الصفوف
    // اللي رجعت والصف الأول (لو موجود) في client_error_logs، عشان نعرف من
    // جهاز حقيقي هل المشكلة في القراءة ولا في العرض. بيتشال بعد ما تقفل.
    // بنسجل كل صف (أول ١٠) بـ id/user/expires: «الصف رجع ولا لأ» و«مين صاحبه»
    // و«وقت انتهائه» هما اللي بيقولوا ليه حالة اتنشرت ومش ظاهرة لصاحبها.
    final List<dynamic> rowsList = rows as List;
    final String shape = rowsList
        .take(10)
        .map((dynamic r) =>
            r is Map ? '${r['id']}:${r['user_id']}:${r['expires_at']}' : '?')
        .join(' | ');
    _logStatusDiagnostic('statuses rows=${rowsList.length} [$shape]');

    // `is Map` مش `is Map<String, dynamic>`: الرد ممكن يرجع Map بمعاملات
    // ديناميكية، والفحص الضيق كان بيرمي الصفوف دي بصمت (شريط فاضي من غير
    // أي خطأ).
    final items = <StatusItem>[
      for (final row in rows as List)
        if (row is Map) StatusItem.fromMap(Map<String, dynamic>.from(row)),
    ];
    // تشخيص تاني: الصفوف رجعت، لكن كام واحد بيعيش بعد فلتر الساعة، وكام
    // واحد منهم بتاعي. لو `live=0` يبقى `expires_at`/ساعة الجهاز، ولو
    // `mine=0` يبقى الحساب اللي فاتح مش صاحب الصفوف.
    final DateTime deviceNow = DateTime.now();
    final int live =
        items.where((StatusItem i) => !i.isExpiredAt(deviceNow)).length;
    final int mineCount = items.where((StatusItem i) => i.userId == _me).length;
    _logStatusDiagnostic('statuses items=${items.length} live=$live '
        'mine=$mineCount me=$_me now=${deviceNow.toUtc().toIso8601String()}');
    if (items.isEmpty) return const StatusFeed.empty();

    final authorIds = <String>{for (final item in items) item.userId};
    final authors = <String, StatusAuthor>{};
    // البروفايلات والمشاهدات مستقلين — الاتنين بيعتمدوا على `items` بس،
    // ومفيش أي واحد فيهم محتاج نتيجة التاني. كانوا ورا بعض، فالشريط كان
    // بيدفع تمن رحلتين شبكة متسلسلتين قبل ما يرسم (وعلى شبكة بطيئة
    // الرحلة ٢–٢.٥ ثانية).
    //
    // كل قراءة بتفشل بهدوء لوحدها: البروفايل مش أساسي (اسم افتراضي)،
    // وفشل المشاهدات معناه «كل حاجة غير مقروءة».
    Future<List<Map<String, dynamic>>> soft(
      Future<List<Map<String, dynamic>>> Function() run,
    ) async {
      try {
        return await run();
      } catch (_) {
        return const <Map<String, dynamic>>[];
      }
    }

    final results = await Future.wait<List<Map<String, dynamic>>>([
      // profiles_public هي الواجهة المسموحة للقراءة (profiles نفسها RLS
      // بيخفي أعمدتها). ولو الحساب مش مفعّل مش بيشوف بروفايلات أصلاً.
      soft(() => _db
          .from('profiles_public')
          .select('id, display_name, avatar_url')
          .inFilter('id', authorIds.toList())),
      soft(() => _db
          .from('status_views')
          .select('status_id')
          .eq('viewer_id', _me)
          .inFilter('status_id', <String>[for (final item in items) item.id])),
    ]);

    for (final row in results[0]) {
      final author = StatusAuthor.fromMap(Map<String, dynamic>.from(row));
      authors[author.id] = author;
    }

    final seen = <String>{};
    for (final row in results[1]) {
      final id = row['status_id'];
      if (id is String) seen.add(id);
    }

    return StatusFeed(items: items, authors: authors, mySeenIds: seen);
  }

  @override
  Future<StatusItem> publishText({
    required String text,
    required int backgroundColor,
  }) async {
    final content = text.trim();
    if (content.isEmpty) throw StateError('empty status');
    final row = await _db
        .from('statuses')
        .insert(<String, dynamic>{
          'user_id': _me,
          'kind': 'text',
          'text_content': content,
          'background_color': backgroundColor,
        })
        .select()
        .single();
    return StatusItem.fromMap(row);
  }

  @override
  Future<StatusItem> publishMedia({
    required StatusMediaBytes media,
    String? caption,
    int? durationMs,
    int? width,
    int? height,
    StatusUploadAbort? abort,
  }) async {
    if (abort?.isAborted ?? false) {
      throw StatusMediaUploadException('aborted', 0);
    }
    // ميديا الحالات على B2: رفع عبر media-upload-url + PUT + media-verify،
    // والمسار status/<uid>/<file> هو هوية الملف — مفيش لينك بيتخزن.
    final path = await _statusMedia.upload(
      uid: _me,
      media: media,
      abort: abort,
    );
    if (abort?.isAborted ?? false) {
      await _statusMedia.delete(path);
      throw StatusMediaUploadException('aborted', 0);
    }

    final base = <String, dynamic>{
      'user_id': _me,
      'kind': media.isVideo ? 'video' : 'image',
      'media_path': path,
      'caption': (caption ?? '').trim().isEmpty ? null : caption!.trim(),
    };
    // media_type/duration_ms أعمدة جديدة: لو الداتابيز لسه ما اترقتش، الإرسال
    // بيرجع 42703 والباك اند مش بيعرف العمود. بننزل للنشر من غيرهم بدل ما
    // النشر كله يفشل.
    // media_type قيمة منطقية ('image'|'video') مش mime — أي mime بيرجع 23514.
    // duration_ms بيتسجل زي ما هو لما نعرفه. حد العميل والسيرفر ٦٠٬٠٠٠ms.
    final full = <String, dynamic>{
      ...base,
      'media_type': media.isVideo ? 'video' : 'image',
      if (durationMs != null && durationMs > 0) 'duration_ms': durationMs,
      // مقاس الفيديو الأصلي — أعمدة جديدة زي media_type/duration_ms،
      // ولو الداتابيز ما اترقتش بيرجع 42703 وبننزل للنشر من غيرهم.
      if (width != null && width > 0) 'media_width': width,
      if (height != null && height > 0) 'media_height': height,
    };

    try {
      Map<String, dynamic> row;
      try {
        // سقف زمني لحفظ الصف: لو الشبكة علّقت بعد رفع ناجح، الرسالة بتوصل
        // للمستخدم بدل ما الشاشة تفضل مستنية للأبد.
        row = await _insertStatus(full).timeout(statusUploadTimeoutFor(0));
      } catch (error) {
        if (!isUndefinedColumnError(error)) rethrow;
        row = await _insertStatus(base).timeout(statusUploadTimeoutFor(0));
      }
      return StatusItem.fromMap(row);
    } on TimeoutException {
      // المهلة مش رفض: النداء ممكن يكون نجح على السيرفر والرد بس هو اللي
      // اتأخر. قبل كده كنا بنمسح الملف هنا زي أي فشل، فلو الصف اتكتب بعد
      // المهلة كانت الحالة تتنشر بمسار ميديا مش موجود — صورتها أو فيديوها
      // مش هيفتحوا خالص، ومسح الملف عمال على بطال.
      //
      // بنسأل السيرفر بالمسار (هو هوية الملف) قبل أي قرار: لو الصف موجود
      // يبقى النشر نجح، وبنرجّعه بدل ما نقول للمستخدم إنه فشل.
      final existing = await _findStatusByMediaPath(path);
      if (existing != null) return StatusItem.fromMap(existing);
      // مش متأكدين إن الصف مش موجود — النداء ممكن يكون لسه في الطريق.
      // الملف بيفضل، ورسالة الفشل بتطلع زي ما هي.
      rethrow;
    } catch (error) {
      // الصف مش اتعمل: الملف مالوش لازمة، وبنشيله عشان الباكت ما يتكومش.
      await _statusMedia.delete(path);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _insertStatus(Map<String, dynamic> row) async {
    final inserted = await _db.from('statuses').insert(row).select().single();
    return Map<String, dynamic>.from(inserted);
  }

  /// هل الصف اتعمل فعلًا بعد مهلة؟ بحث بمسار الميديا — هو هوية الملف.
  ///
  /// أي فشل في البحث بيرجع null من غير ما يرمي: «مش عارفين» مش دليل على إن
  /// الصف مش موجود، والقرار اللي بعدها (نسيب الملف) هو الصح في الحالتين.
  Future<Map<String, dynamic>?> _findStatusByMediaPath(String path) async {
    try {
      final rows = await _db
          .from('statuses')
          .select()
          .eq('user_id', _me)
          .eq('media_path', path)
          .limit(1);
      if (rows is! List || rows.isEmpty) return null;
      final row = rows.first;
      return row is Map ? Map<String, dynamic>.from(row) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> markViewed(String statusId) async {
    try {
      await _db.from('status_views').upsert(
        <String, dynamic>{'status_id': statusId, 'viewer_id': _me},
        onConflict: 'status_id,viewer_id',
        ignoreDuplicates: true,
      );
    } catch (_) {
      // الحالة انتهت أو اتشالت في نفس اللحظة: مفيش حاجة تتسجل، ومفيش داعي
      // نزعج المستخدم.
    }
  }

  @override
  Future<List<StatusViewer>> viewers(String statusId) async {
    final rows = await _db
        .from('status_views')
        .select('viewer_id, viewed_at')
        .eq('status_id', statusId)
        .order('viewed_at', ascending: false);

    final ids = <String>[];
    final times = <String, DateTime>{};
    for (final row in rows as List) {
      if (row is Map && row['viewer_id'] is String) {
        final id = row['viewer_id'] as String;
        ids.add(id);
        final raw = row['viewed_at'];
        if (raw is String) {
          final parsed = DateTime.tryParse(raw);
          if (parsed != null) times[id] = parsed.toLocal();
        }
      }
    }
    if (ids.isEmpty) return const <StatusViewer>[];

    final names = <String, String>{};
    try {
      final profiles = await _db
          .from('profiles_public')
          .select('id, display_name')
          .inFilter('id', ids);
      for (final row in profiles as List) {
        if (row is Map && row['id'] is String) {
          names[row['id'] as String] = (row['display_name'] as String?) ?? '';
        }
      }
    } catch (error) {
      // الأسماء ناقصة مش معناها إن المشاهدين من غير أسماء: خطأ RLS أو ترحيل
      // لسه ما اتطبقش كان بيوصل لشاشة المشاهدين كقائمة أسماء فاضية.
      // اللي بيتبعت للتشخيص تصنيف مغلق من `failureKindOf`: مفيش معرّف ولا
      // اسم، ولا نص الاستثناء، ولا الـstack.
      if (!isOfflineError(error)) {
        recordOncePerSession(
          failureKindOf(error),
          null,
          stage: 'status.viewerNames',
          ignoreOffline: false,
        );
      }
    }

    return <StatusViewer>[
      for (final id in ids)
        StatusViewer(
          userId: id,
          displayName: names[id] ?? '',
          viewedAt: times[id] ?? DateTime.now(),
        ),
    ];
  }

  @override
  Future<void> deleteStatus(StatusItem item) async {
    await _db.from('statuses').delete().eq('id', item.id);
    final path = item.mediaPath;
    if (path != null && path.isNotEmpty) {
      // الصف اتشال؛ لو حذف الملف فشل، التنظيف الدوري هيمسحه.
      await _statusMedia.delete(path);
    }
  }

  @override
  Future<int> viewerCount(String statusId) async {
    // عدّاد على السيرفر بدل تنزيل كل صفوف المشاهدين.
    //
    // الحالة اللي شافها ألف واحد كانت بتنزّل ألف معرّف مستخدم لمجرد
    // عرض رقم — نفس اللي `myBlockedCount` بيعمله في مستودع المحادثات.
    //
    // **مفيش catch بيرجّع صفر:** الشبكة المقطوعة كانت بتتحوّل لـ«لا مشاهدات
    // بعد» — المستخدم يفتكر إن حد ما شافش حالته وهو مش عارف أصلًا. الفشل
    // بيطلع لفوق والكبسولة بتقول «مش قادر أجيب المشاهدين».
    return await _db
        .from('status_views')
        .count(CountOption.exact)
        .eq('status_id', statusId);
  }

  @override
  Future<void> replyToStatus({
    required StatusItem item,
    required String text,
  }) async {
    final content = text.trim();
    if (content.isEmpty) return;
    final me = _me;

    // المحادثة الفردية بيني وبين صاحب الحالة (الدالة بتعملها لو مش موجودة).
    final chatId = await _db.rpc<dynamic>(
      'create_direct_chat',
      params: <String, dynamic>{'p_other': item.userId},
    );
    if (chatId is! String) throw StateError('chat unavailable');

    await _db.from('messages').insert(<String, dynamic>{
      'chat_id': chatId,
      'sender_id': me,
      // معرّف العميل: من غيره أي إعادة محاولة (شبكة قطعت بعد ما الصف
      // اتكتب) بتعمل رد مكرر في نفس المحادثة.
      'client_msg_id': newClientMessageId(),
      'content': content,
      'type': 'text',
      // الاقتباس بيفضل مفهوم بعد ما الحالة تختفي: النص المختصر + معرّفها.
      'metadata': <String, dynamic>{
        'status_reply': <String, dynamic>{
          'status_id': item.id,
          'author_id': item.userId,
          'snippet': item.displayText.length > 80
              ? '${item.displayText.substring(0, 80)}…'
              : item.displayText,
          'kind': item.kind,
        },
      },
    });
  }

  @override
  Future<void> reportStatus({
    required StatusItem item,
    required String reason,
  }) async {
    await _db.from('status_reports').insert(<String, dynamic>{
      'status_id': item.id,
      'owner_id': item.userId,
      'reporter_id': _me,
      'reason': reason,
    });
  }

  @override
  Future<String> saveStatus(
    StatusItem item, {
    void Function(double? progress)? onProgress,
  }) async {
    // على الويب مفيش `dart:io`: `getApplicationDocumentsDirectory` و`File`
    // بيرموا UnsupportedError، فالمستخدم كان بيدوس «حفظ» ومفيش أي رد.
    // التنزيل على الويب بيتم من المتصفح، فبنرجّع رسالة مفهومة بدل الانهيار.
    if (kIsWeb) {
      return 'الحفظ على الجهاز مش متاح في المتصفح — افتح الملف من المشاركة';
    }
    // الصور والفيديوهات بتتحفظ كملف في مجلد التطبيق، والنص كملف نصي.
    // الرسالة بتقول المكان بالظبط.
    //
    // العيب اللي كان هنا: الفيديو ما كانش ليه فرع، فكان بيقع على فرع النص
    // ويتحفظ ملف .txt فيه التعليق — يعني المستخدم يضغط «حفظ على الجهاز» على
    // فيديو فيطلع له ملف نصي. دلوقتي أي حالة عليها ميديا بتتنزّل بامتدادها.
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/status_saved');
    if (!await folder.exists()) await folder.create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;

    final mediaPath = item.mediaPath ?? '';
    if (!item.isText && mediaPath.isNotEmpty) {
      final url = await _statusMedia.readUrl(mediaPath);
      if (url == null) return 'مش قادر أجيب الملف، جرّب تاني';
      final file =
          File('${folder.path}/status_$stamp.${statusSaveExtension(item)}');
      // التنزيل بيتكتب على دفعات عشان نقدر نقول للمستخدم هو وصل فين.
      if (!await _downloadToFile(url, file, onProgress: onProgress)) {
        return 'مش قادر أجيب الملف، جرّب تاني';
      }
      return 'تم الحفظ في ${file.path}';
    }

    final file =
        File('${folder.path}/status_$stamp.${statusSaveExtension(item)}');
    await file.writeAsString(item.displayText);
    return 'تم الحفظ في ${file.path}';
  }

  /// بتنزّل لينك الميديا في ملف، وبترجّع false لو فشلت.
  ///
  /// مهلة ٣٠ ثانية: من غيرها لينك بيرجع ببطء أو بيعلّق كان بيسيب الشاشة
  /// مستنية للأبد. ولو التنزيل اتقطع، الملف الناقص بيتشال عشان ما يفضلش
  /// ملف نصفه موجود يتفتح غلط.
  Future<bool> _downloadToFile(
    String url,
    File file, {
    void Function(double? progress)? onProgress,
  }) async {
    const timeout =
        Duration(seconds: 30); // design-lint: ok (مهلة شبكة، مش حركة)
    try {
      final request = await _sharedHttp.getUrl(Uri.parse(url)).timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await _deleteQuietly(file);
        return false;
      }
      final total = response.contentLength;
      final sink = file.openWrite();
      var written = 0;
      onProgress?.call(total > 0 ? 0 : null);
      try {
        await for (final chunk in response.timeout(timeout)) {
          sink.add(chunk);
          written += chunk.length;
          if (total > 0) {
            onProgress?.call((written / total).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      onProgress?.call(1);
      return true;
    } catch (_) {
      await _deleteQuietly(file);
      return false;
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // التنظيف أحسن حاجة نحاولها؛ مفيش داعي نزعج المستخدم بيه.
    }
  }

  @override
  Future<String?> audienceLabel() async {
    try {
      final rows = await _db
          .from('privacy_settings')
          .select('status')
          .eq('user_id', _me)
          .limit(1);
      final list = rows as List;
      if (list.isEmpty) return null;
      final value = (list.first as Map)['status'];
      return statusAudienceLabel('$value');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<String>> mutedAuthorIds() => _mutes.mutedIds();

  @override
  Future<bool> isAuthorMuted(String authorId) => _mutes.isMuted(authorId);

  @override
  Future<void> setAuthorMuted(String authorId, bool muted) =>
      _mutes.setMuted(authorId, muted);

  @override
  Future<StatusReactions> reactions(String statusId) async {
    final me = _db.auth.currentUser?.id;
    final rows = await _db
        .from('status_reactions')
        .select('user_id, emoji')
        .eq('status_id', statusId);
    final counts = <String, int>{};
    final reactors = <String, List<String>>{};
    String? mine;
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row as Map);
      final emoji = map['emoji'] as String?;
      final uid = map['user_id'] as String?;
      if (emoji == null || emoji.isEmpty) continue;
      counts[emoji] = (counts[emoji] ?? 0) + 1;
      if (uid != null && uid.isNotEmpty) {
        reactors.putIfAbsent(emoji, () => <String>[]).add(uid);
        if (me != null && uid == me) mine = emoji;
      }
    }
    return StatusReactions(counts: counts, mine: mine, reactors: reactors);
  }

  @override
  Future<String?> toggleReaction({
    required String statusId,
    required String emoji,
  }) async {
    final result = await _db.rpc('toggle_status_reaction', params: {
      'p_status': statusId,
      'p_emoji': emoji,
    });
    return result as String?;
  }

  @override
  Stream<String> watchReactionChanges(String statusId) {
    late final StreamController<String> controller;
    RealtimeChannel? channel;
    controller = StreamController<String>.broadcast(
      onListen: () {
        channel = _db.channel('status-reactions:$statusId')
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'status_reactions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'status_id',
              value: statusId,
            ),
            callback: (_) {
              if (!controller.isClosed) controller.add(statusId);
            },
          )
          ..subscribe();
      },
      onCancel: () async {
        final current = channel;
        channel = null;
        // `removeChannel` مش `unsubscribe` بس: القناة بتفضل متسجّلة في
        // الـclient بعد الـunsubscribe، فكل فتح لحالة كان بيسيب قناة
        // وراه (والـclient بيمنع تكرار نفس الموضوع، فالحالة التانية
        // كانت ممكن تفضل من غير تحديثات).
        if (current != null) {
          try {
            await _db.removeChannel(current);
          } catch (_) {
            // القناة اتقفلت خلاص
          }
        }
        await controller.close();
      },
    );
    return controller.stream;
  }

  @override
  Future<int> cleanupExpired() async {
    try {
      final result = await _db.rpc('cleanup_expired_statuses');
      if (result is int) return result;
      if (result is num) return result.toInt();
      return 0;
    } catch (_) {
      return 0;
    }
  }
}

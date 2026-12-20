import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_service.dart';
import 'media_storage.dart';
import 'models/status.dart';
import 'status_repository.dart';

/// التنفيذ الحقيقي على Supabase.
///
/// الصلاحيات مش هنا: كل قرار «مين يشوف حالة مين» في RLS جوه
/// supabase/patch_037_statuses.sql (دالة can_see_status). الطبقة دي بتعمل
/// الاستعلامات بس، فأي خطأ في السياسة بيظهر كصف مش موجود، مش كتسريب.
class SupabaseStatusRepository implements StatusRepository {
  SupabaseStatusRepository({SupabaseClient? client, MediaStorage? storage})
      : _client = client,
        _mediaStorage = storage;

  /// الاتنين بيتقروا وقت الاستخدام مش وقت الإنشاء: الشاشة بتعمل الكائن
  /// في initState، ولو Supabase لسه ما اتهيأش (اختبار ودجت) الإنشاء نفسه
  /// ما يفشلش، والفشل بيظهر كخطأ تحميل عادي.
  final SupabaseClient? _client;
  final MediaStorage? _mediaStorage;

  SupabaseClient get _db => _client ?? Supabase.instance.client;
  MediaStorage get _storage => _mediaStorage ?? activeMediaStorage;

  /// نفس اسم مجلد الحالات في باكت الميديا. الباكت واحد، والمجلد الأول
  /// هو اللي بيفرّق (سياسات التخزين بتتحقق منه).
  static const String mediaFolder = 'status';

  String get _me {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw StateError('not signed in');
    return id;
  }

  @override
  Future<StatusFeed> loadFeed() async {
    final now = DateTime.now().toUtc();
    final rows = await _db
        .from('statuses')
        .select()
        .gt('expires_at', now.toIso8601String())
        .order('created_at', ascending: true);

    final items = <StatusItem>[
      for (final row in rows as List)
        if (row is Map<String, dynamic>) StatusItem.fromMap(row),
    ];
    if (items.isEmpty) return const StatusFeed.empty();

    final authorIds = <String>{for (final item in items) item.userId};
    final authors = <String, StatusAuthor>{};
    try {
      // profiles_public هي الواجهة المسموحة للقراءة (profiles نفسها RLS بيخفي
      // أعمدتها). ولو الحساب مش مفعّل مش بيشوف بروفايلات أصلاً — ساعتها بنعرض
      // الاسم الافتراضي بدل ما الشريط يقع.
      final profiles = await _db
          .from('profiles_public')
          .select('id, display_name, avatar_url')
          .inFilter('id', authorIds.toList());
      for (final row in profiles as List) {
        if (row is Map<String, dynamic>) {
          final author = StatusAuthor.fromMap(row);
          authors[author.id] = author;
        }
      }
    } catch (_) {
      // البروفايل مش أساسي: لو رجع فاضي بنعرض الحالة باسم افتراضي.
    }

    final seen = <String>{};
    try {
      final views = await _db
          .from('status_views')
          .select('status_id')
          .eq('viewer_id', _me)
          .inFilter('status_id', <String>[for (final item in items) item.id]);
      for (final row in views as List) {
        if (row is Map && row['status_id'] is String) {
          seen.add(row['status_id'] as String);
        }
      }
    } catch (_) {
      // القراءة فشلت: بنعتبر كل حاجة غير مقروءة، والحلقة هتتصلح أول ما
      // التسجيل ينجح تاني.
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
  Future<StatusItem> publishImage({
    required PickedMedia media,
    String? caption,
  }) async {
    // نفس مسار الميديا بالحرف: <folder>/<uid>/<file>. الرفع بيرجع المسار،
    // والمسار هو هوية الملف — مفيش لينكات بتتخزن.
    final path = await _storage.upload(
      chatId: mediaFolder,
      uid: _me,
      media: media,
    );

    try {
      final row = await _db
          .from('statuses')
          .insert(<String, dynamic>{
            'user_id': _me,
            'kind': 'image',
            'media_path': path,
            'media_width': media.width,
            'media_height': media.height,
            'caption': (caption ?? '').trim().isEmpty ? null : caption!.trim(),
          })
          .select()
          .single();
      return StatusItem.fromMap(row);
    } catch (error) {
      // الصف مش اتعمل: الملف مالوش لازمة، وبنشيله عشان الباكت ما يتكومش.
      try {
        await _storage.delete(path);
      } catch (_) {}
      rethrow;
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
    } catch (_) {}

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
      try {
        await _storage.delete(path);
      } catch (_) {
        // الصف اتشال؛ الملف هيتشال في التنظيف الدوري لو فضل.
      }
    }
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

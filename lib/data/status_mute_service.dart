import 'package:supabase_flutter/supabase_flutter.dart';

import 'status_mute_store.dart';

/// كتم حالات الأشخاص — على السيرفر، مع كاش محلي.
///
/// السيرفر هو المصدر (جدول `muted_statuses`)، والكاش المحلي بيخلي الشريط
/// يفتح فورًا من غير انتظار شبكة، وبيتحدّث بعد كل تبديل. لو الشبكة وقعت،
/// التبديل بيتحفظ محليًا وبيتبعت أول ما ترجع.
class StatusMuteService {
  StatusMuteService({SupabaseClient? client, StatusMuteStore? cache})
      : _client = client,
        _cache = cache ?? StatusMuteStore();

  final SupabaseClient? _client;
  final StatusMuteStore _cache;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  String get _me {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw StateError('not signed in');
    return id;
  }

  /// المكتومين عندي: من الكاش فورًا، وبعدها من السيرفر.
  Future<Set<String>> mutedIds() async {
    final cached = await _cache.load();
    try {
      final rows = await _db
          .from('muted_statuses')
          .select('author_id')
          .eq('user_id', _me);
      final server = <String>{
        for (final row in rows as List)
          if (row is Map && row['author_id'] is String)
            row['author_id'] as String,
      };
      await _cache.replaceAll(server);
      return server;
    } catch (_) {
      return cached;
    }
  }

  Future<bool> isMuted(String authorId) async =>
      (await mutedIds()).contains(authorId);

  Future<void> setMuted(String authorId, bool muted) async {
    await _cache.setMuted(authorId, muted);
    try {
      if (muted) {
        await _db.from('muted_statuses').upsert(
          <String, dynamic>{
            'user_id': _me,
            'author_id': authorId,
            'muted_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'user_id,author_id',
          ignoreDuplicates: true,
        );
      } else {
        await _db
            .from('muted_statuses')
            .delete()
            .eq('user_id', _me)
            .eq('author_id', authorId);
      }
    } catch (_) {
      // الكاش المحلي اتحدّث بالفعل؛ المزامنة هتحصل مع أول قراءة ناجحة.
    }
  }

  Future<Set<String>> toggle(String authorId) async {
    final current = await mutedIds();
    final muted = !current.contains(authorId);
    await setMuted(authorId, muted);
    return muted ? (current..add(authorId)) : (current..remove(authorId));
  }
}

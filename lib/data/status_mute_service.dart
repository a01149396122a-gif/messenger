import 'package:flutter/foundation.dart' show visibleForTesting;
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

  /// تغييرات محلية لسه ما وصلتش السيرفر: authorId → مكتوم؟
  ///
  /// من غير القائمة دي، أول قراءة ناجحة بعد فشل المزامنة كانت بتستبدل
  /// الكاش المحلي بحالة السيرفر، فالكتم اللي المستخدم عمله والنت قاطع
  /// بيضيع من غير أي أثر (والتعليق القديم كان بيقول العكس).
  final Map<String, bool> _pending = <String, bool>{};

  /// بيتحمل مرة واحدة من التخزين المحلي (تبديل حصل في جلسة سابقة).
  Future<void>? _pendingReady;

  Future<void> _ready() => _pendingReady ??= () async {
        final stored = await _cache.loadPending();
        // اللي في الذاكرة أحدث: بنسيب قيمه زي ما هي.
        stored.forEach((authorId, muted) => _pending.putIfAbsent(
              authorId,
              () => muted,
            ));
      }();

  /// للتجربة: اللي لسه مستني مزامنة.
  @visibleForTesting
  Map<String, bool> get debugPending => Map<String, bool>.from(_pending);

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  String get _me {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw StateError('not signed in');
    return id;
  }

  /// المكتومين عندي: من الكاش فورًا، وبعدها من السيرفر.
  Future<Set<String>> mutedIds() async {
    await _ready();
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
      // اللي المستخدم غيّره والنت كان قاطع لسه ما وصلش السيرفر: رأيه هو
      // الأحدث، فبيتطبّق فوق حالة السيرفر بدل ما تتمسح.
      final merged = _applyPending(server);
      await _cache.replaceAll(merged);
      // وبنحاول نبعت المعلّق دلوقتي (النت رجع): اللي ينجح بيتشال من القائمة.
      await _flushPending();
      return merged;
    } catch (_) {
      return _applyPending(cached);
    }
  }

  Future<bool> isMuted(String authorId) async =>
      (await mutedIds()).contains(authorId);

  Future<void> setMuted(String authorId, bool muted) async {
    await _ready();
    await _cache.setMuted(authorId, muted);
    // التغيير ده مش على السيرفر بعد. بيفضل في القائمة (وفي التخزين) لحد ما
    // المزامنة تنجح، عشان أول قراءة ناجحة ما تمسحوش.
    _pending[authorId] = muted;
    await _cache.savePending(_pending);
    if (await _send(authorId, muted) && _pending[authorId] == muted) {
      _pending.remove(authorId);
      await _cache.savePending(_pending);
    }
  }

  Future<Set<String>> toggle(String authorId) async {
    final current = await mutedIds();
    final muted = !current.contains(authorId);
    await setMuted(authorId, muted);
    return muted ? (current..add(authorId)) : (current..remove(authorId));
  }

  /// بيطبّق التغييرات المعلّقة فوق مجموعة جاية من السيرفر (أو من الكاش).
  Set<String> _applyPending(Set<String> base) {
    if (_pending.isEmpty) return Set<String>.from(base);
    final merged = Set<String>.from(base);
    _pending.forEach((authorId, muted) {
      if (muted) {
        merged.add(authorId);
      } else {
        merged.remove(authorId);
      }
    });
    return merged;
  }

  /// بيحاول يبعت كل تغيير معلّق. اللي يفشل بيفضل في القائمة للمرة الجاية.
  Future<void> _flushPending() async {
    if (_pending.isEmpty) return;
    var changed = false;
    for (final entry in Map<String, bool>.from(_pending).entries) {
      final ok = await _send(entry.key, entry.value);
      if (ok && _pending[entry.key] == entry.value) {
        _pending.remove(entry.key);
        changed = true;
      }
    }
    if (changed) await _cache.savePending(_pending);
  }

  /// كتابة واحدة على السيرفر. `false` = الشبكة (أو الصلاحية) ما ساعدتش.
  Future<bool> _send(String authorId, bool muted) async {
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
      return true;
    } catch (_) {
      return false;
    }
  }
}

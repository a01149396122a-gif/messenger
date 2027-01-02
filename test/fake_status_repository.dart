import 'dart:async';

import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/data/status_repository.dart';

/// بديل الشبكة في الاختبارات: نفس العقد، بدون Supabase.
class FakeStatusRepository implements StatusRepository {
  FakeStatusRepository({StatusFeed? feed})
      : _feed = feed ?? const StatusFeed.empty();

  StatusFeed _feed;

  final List<String> viewed = <String>[];
  final List<String> deleted = <String>[];
  final List<Map<String, Object?>> publishedText = <Map<String, Object?>>[];
  final List<Map<String, Object?>> publishedImages = <Map<String, Object?>>[];
  int cleanupCalls = 0;
  Object? deleteError;
  Object? loadError;
  Object? publishError;

  /// لو اتحط، نداء مشاهدي الحالة بيرمي بيه بدل ما يرجّع القايمة.
  Object? viewersError;

  /// لو اتحط، نداء كتم صاحب الحالة بيرمي بيه.
  Object? muteError;

  /// مشاهدي كل حالة: status id → قائمة المشاهدين.
  Map<String, List<StatusViewer>> viewersByStatus =
      <String, List<StatusViewer>>{};

  /// عدد مرات تحميل الشريط — الاختبارات بتتأكد بيه إن الشريط بيعيد القراءة.
  int loadCalls = 0;

  /// المستخدم اللي بيعمل التفاعل في الاختبار.
  String myId = 'me';

  /// تفاعلات كل حالة: status id → إمبوجي → قائمة الـids اللي حطوه.
  final Map<String, Map<String, List<String>>> reactionsByStatus =
      <String, Map<String, List<String>>>{};

  /// عدد نداءات تبديل التفاعل — بيتأكد إن الضغط وصل للريبو.
  int toggleCalls = 0;

  @override
  Future<StatusReactions> reactions(String statusId) async {
    final map = reactionsByStatus[statusId] ?? const <String, List<String>>{};
    final counts = <String, int>{
      for (final entry in map.entries) entry.key: entry.value.length,
    };
    String? mine;
    for (final entry in map.entries) {
      if (entry.value.contains(myId)) mine = entry.key;
    }
    return StatusReactions(
      counts: counts,
      mine: mine,
      reactors: <String, List<String>>{
        for (final entry in map.entries)
          entry.key: List<String>.from(entry.value),
      },
    );
  }

  @override
  Future<String?> toggleReaction({
    required String statusId,
    required String emoji,
  }) async {
    toggleCalls++;
    final map = reactionsByStatus.putIfAbsent(
      statusId,
      () => <String, List<String>>{},
    );
    String? current;
    for (final entry in map.entries) {
      if (entry.value.contains(myId)) current = entry.key;
    }
    if (current != null) {
      map[current]!.remove(myId);
      if (map[current]!.isEmpty) map.remove(current);
    }
    if (current == emoji) return null;
    map.putIfAbsent(emoji, () => <String>[]).add(myId);
    return emoji;
  }

  @override
  Stream<String> watchReactionChanges(String statusId) =>
      Stream<String>.empty();

  /// بوابة لاختبار الإلغاء: لو موجودة، رفع الميديا بيستناها، ولو الرفع اتلغى
  /// في الوقت ده بيرمي استثناء إلغاء زي التنفيذ الحقيقي بالظبط.
  Completer<void>? publishGate;

  @override
  Future<StatusFeed> loadFeed() async {
    loadCalls++;
    final error = loadError;
    if (error != null) throw error;
    return _feed;
  }

  void setFeed(StatusFeed feed) => _feed = feed;

  @override
  Future<StatusItem> publishText({
    required String text,
    required int backgroundColor,
  }) async {
    final error = publishError;
    if (error != null) throw error;
    publishedText.add(<String, Object?>{
      'text': text,
      'backgroundColor': backgroundColor,
    });
    final item = StatusItem(
      id: 'new-${publishedText.length}',
      userId: 'me',
      kind: 'text',
      text: text,
      backgroundColor: backgroundColor,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
    );
    return item;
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
    final gate = publishGate;
    if (gate != null) {
      await gate.future;
      if (abort?.isAborted ?? false) {
        throw StatusMediaUploadException('aborted', 0);
      }
    }
    // نفس بوابة النوع اللي في `StatusMedia.upload` على المسار الحقيقي:
    // من غيرها التست بيعدّي نوع مرفوض من غير ما يشوف الرفض.
    final String? rejection = statusTypeRejection(media.mime);
    if (rejection != null) throw StatusMediaUnsupported(rejection);
    final error = publishError;
    if (error != null) throw error;
    publishedImages.add(<String, Object?>{
      'name': media.name,
      'caption': caption,
      'mime': media.mime,
      'isVideo': media.isVideo,
      'kind': media.isVideo ? 'video' : 'image',
      'durationMs': durationMs,
      'width': width,
      'height': height,
    });
    return StatusItem(
      id: 'img-${publishedImages.length}',
      userId: 'me',
      kind: media.isVideo ? 'video' : 'image',
      mediaPath: 'status/me/${media.name}',
      caption: caption,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
    );
  }

  @override
  Future<void> markViewed(String statusId) async {
    viewed.add(statusId);
  }

  @override
  int viewerCalls = 0;

  Future<List<StatusViewer>> viewers(String statusId) async {
    final err = viewersError;
    if (err != null) throw err;
    viewerCalls++;
    return viewersByStatus[statusId] ?? const <StatusViewer>[];
  }

  @override
  Future<void> deleteStatus(StatusItem item) async {
    final error = deleteError;
    if (error != null) throw error;
    deleted.add(item.id);
  }

  @override
  Future<int> cleanupExpired() async {
    cleanupCalls++;
    return 0;
  }

  @override
  Future<int> viewerCount(String statusId) async {
    final Object? error = viewersError;
    if (error != null) throw error;
    return (viewersByStatus[statusId] ?? const <StatusViewer>[]).length;
  }

  final List<String> replies = <String>[];
  final List<String> reports = <String>[];
  final Set<String> mutedAuthors = <String>{};

  /// عدد نداءات `replyToStatus` — التست بيستخدمه يثبت إن دوسة الإيموجي
  /// **مش** بتبعت رسالة.
  int replyCalls = 0;

  @override
  Future<void> replyToStatus({
    required StatusItem item,
    required String text,
  }) async {
    replyCalls++;
    replies.add(text);
  }

  @override
  Future<void> reportStatus({
    required StatusItem item,
    required String reason,
  }) async {
    reports.add(reason);
  }

  /// بوابة لاختبار الحفظ: لو موجودة، الحفظ بيستناها.
  Completer<void>? saveGate;

  @override
  Future<String> saveStatus(
    StatusItem item, {
    void Function(double? progress)? onProgress,
  }) async {
    onProgress?.call(0);
    final gate = saveGate;
    if (gate != null) await gate.future;
    onProgress?.call(0.5);
    onProgress?.call(1);
    return 'تم الحفظ في /tmp/status';
  }

  /// سطر الجمهور في شاشة النشر (null = مش معروف).
  String? audience;

  @override
  Future<String?> audienceLabel() async => audience;

  @override
  Future<Set<String>> mutedAuthorIds() async => Set<String>.from(mutedAuthors);

  @override
  Future<bool> isAuthorMuted(String authorId) async =>
      mutedAuthors.contains(authorId);

  @override
  Future<void> setAuthorMuted(String authorId, bool muted) async {
    final err = muteError;
    if (err != null) throw err;
    if (muted) {
      mutedAuthors.add(authorId);
    } else {
      mutedAuthors.remove(authorId);
    }
  }
}

/// حالة نصية جاهزة للاختبارات.
StatusItem fakeTextStatus({
  required String id,
  required String userId,
  String text = 'حالة',
  DateTime? createdAt,
  Duration ttl = const Duration(hours: 24),
}) {
  final created = createdAt ?? DateTime(2026, 12, 20, 12);
  return StatusItem(
    id: id,
    userId: userId,
    kind: 'text',
    text: text,
    backgroundColor: 0xFF164634,
    createdAt: created,
    expiresAt: created.add(ttl),
  );
}

StatusAuthor fakeAuthor(String id, String name) =>
    StatusAuthor(id: id, displayName: name);

/// حالة فيديو جاهزة للاختبارات.
StatusItem fakeVideoStatus({
  required String id,
  required String userId,
  int? durationMs,
  DateTime? createdAt,
  Duration ttl = const Duration(hours: 24),
}) {
  final created = createdAt ?? DateTime(2026, 12, 20, 12);
  return StatusItem(
    id: id,
    userId: userId,
    kind: 'video',
    mediaPath: 'status/$userId/$id.mp4',
    durationMs: durationMs,
    createdAt: created,
    expiresAt: created.add(ttl),
  );
}

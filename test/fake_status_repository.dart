import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/models/status.dart';
import 'package:messenger/data/status_repository.dart';

/// بديل الشبكة في الاختبارات: نفس العقد، بدون Supabase.
class FakeStatusRepository implements StatusRepository {
  FakeStatusRepository({StatusFeed? feed}) : _feed = feed ?? const StatusFeed.empty();

  StatusFeed _feed;

  final List<String> viewed = <String>[];
  final List<String> deleted = <String>[];
  final List<Map<String, Object?>> publishedText = <Map<String, Object?>>[];
  final List<Map<String, Object?>> publishedImages = <Map<String, Object?>>[];
  int cleanupCalls = 0;
  Object? loadError;
  Object? publishError;

  /// مشاهدي كل حالة: status id → قائمة المشاهدين.
  Map<String, List<StatusViewer>> viewersByStatus = <String, List<StatusViewer>>{};

  /// عدد مرات تحميل الشريط — الاختبارات بتتأكد بيه إن الشريط بيعيد القراءة.
  int loadCalls = 0;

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
  Future<StatusItem> publishImage({
    required PickedMedia media,
    String? caption,
  }) async {
    final error = publishError;
    if (error != null) throw error;
    publishedImages.add(<String, Object?>{
      'name': media.name,
      'caption': caption,
    });
    return StatusItem(
      id: 'img-${publishedImages.length}',
      userId: 'me',
      kind: 'image',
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
  Future<List<StatusViewer>> viewers(String statusId) async =>
      viewersByStatus[statusId] ?? const <StatusViewer>[];

  @override
  Future<void> deleteStatus(StatusItem item) async {
    deleted.add(item.id);
  }

  @override
  Future<int> cleanupExpired() async {
    cleanupCalls++;
    return 0;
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

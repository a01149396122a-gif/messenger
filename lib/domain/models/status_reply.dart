/// رد على حالة: اللمحة اللي بتتحفظ مع الرسالة في `metadata.status_reply`.
///
/// الحالة بتختفي بعد ٢٤ ساعة، فالنص المختصر بيتحفظ مع الرد عشان الرسالة
/// تفضل مفهومة بعد ما الحالة تروح.
class StatusReply {
  const StatusReply({
    required this.statusId,
    required this.authorId,
    required this.snippet,
    required this.kind,
  });

  final String statusId;
  final String authorId;

  /// أول ٨٠ حرف من نص الحالة (بترجع جاهزة من الكتابة).
  final String snippet;

  /// نوع الحالة: نص / صورة / فيديو.
  final String kind;

  /// بيقرا `metadata.status_reply`. بترجّع null لو مش موجودة أو شكلها غلط.
  ///
  /// الدالة دي هي **القارئ الوحيد** لـ`status_reply` في المشروع: قبلها كان
  /// بيتكتب في `supabase_status_repository` ومحدش بيقراه، فالرد على حالة
  /// كان بيوصل نص عريان من غير أي إشارة إنه رد على حالة.
  static StatusReply? fromMetadata(Object? metadata) {
    if (metadata is! Map) return null;
    final Object? raw = metadata['status_reply'];
    if (raw is! Map) return null;
    final Object? id = raw['status_id'];
    final Object? author = raw['author_id'];
    if (id is! String || id.isEmpty) return null;
    if (author is! String || author.isEmpty) return null;
    final Object? snippet = raw['snippet'];
    final Object? kind = raw['kind'];
    return StatusReply(
      statusId: id,
      authorId: author,
      snippet: snippet is String ? snippet.trim() : '',
      kind: kind is String ? kind : 'text',
    );
  }

  /// النص اللي بيتعرض في الكارت. فاضي لو الحالة كانت ميديا من غير نص.
  String get label => snippet.isEmpty ? 'حالة' : snippet;
}

/// رسالة واحدة في محادثة.
///
/// seq: رقم متزايد لكل محادثة، بيتحسب في الداتابيز (تريجر)، ومستخدم
/// في الترتيب والـ pagination بدل created_at.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.seq,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.type = 'text',
    this.editedAt,
    this.deletedAt,
    this.replyTo,
    this.metadata,
    this.revision = 0,
  });

  final String id;
  final String chatId;
  final int seq;
  final String senderId;
  final String content;
  final String type;
  final DateTime createdAt;
  final DateTime? editedAt;
  final DateTime? deletedAt;

  /// الرسالة المردود عليها (uuid) — الحماية في الداتابيز بتتحقق إنها
  /// في نفس المحادثة.
  final String? replyTo;

  /// بيانات المرفق: path/name/size/mime/width/height.
  final Map<String, dynamic>? metadata;

  /// عدّاد المزامنة: بيتغير عند الإنشاء والتعديل والحذف.
  /// الترتيب على الشاشة بيفضل بالـ seq؛ الـ revision للمزامنة بس.
  final int revision;

  String? get attachmentPath => metadata?['path'] as String?;
  String? get attachmentName => metadata?['name'] as String?;
  String? get attachmentMime => metadata?['mime'] as String?;
  int get attachmentSize => (metadata?['size'] as num?)?.toInt() ?? 0;

  bool get isImage => type == 'image';
  bool get isFile => type == 'file';
  bool get isVoice => type == 'voice';

  /// طول الرسالة الصوتية بالثواني (من الـ metadata).
  int get voiceSeconds =>
      ((metadata?['duration'] as num?)?.toDouble() ?? 0).round();

  bool get isDeleted => deletedAt != null;

  ChatMessage copyWith({String? content, DateTime? editedAt, DateTime? deletedAt}) => ChatMessage(
        id: id,
        chatId: chatId,
        seq: seq,
        senderId: senderId,
        content: content ?? this.content,
        type: type,
        createdAt: createdAt,
        editedAt: editedAt ?? this.editedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final created = map['created_at'];
    final edited = map['edited_at'];
    final deleted = map['deleted_at'];
    return ChatMessage(
      id: map['id'] as String,
      chatId: map['chat_id'] as String,
      seq: (map['seq'] as num?)?.toInt() ?? 0,
      senderId: (map['sender_id'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'text',
      createdAt: created is String ? (DateTime.tryParse(created)?.toLocal() ?? DateTime.now()) : DateTime.now(),
      editedAt: edited is String ? DateTime.tryParse(edited)?.toLocal() : null,
      deletedAt: deleted is String ? DateTime.tryParse(deleted)?.toLocal() : null,
      revision: (map['revision'] as num?)?.toInt() ?? 0,
      replyTo: map['reply_to'] as String?,
      metadata: map['metadata'] is Map
          ? Map<String, dynamic>.from(map['metadata'] as Map)
          : null,
    );
  }

  Map<String, dynamic> toLocalJson() => <String, dynamic>{
        'id': id,
        'chat_id': chatId,
        'seq': seq,
        'sender_id': senderId,
        'content': content,
        'type': type,
        'created_at': createdAt.toIso8601String(),
        'edited_at': editedAt?.toIso8601String(),
        'deleted_at': deletedAt?.toIso8601String(),
        'revision': revision,
        'reply_to': replyTo,
        'metadata': metadata,
      };
}

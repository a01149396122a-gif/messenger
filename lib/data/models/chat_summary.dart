/// أدوار العضو في المحادثة.
enum ChatRole { owner, admin, member, reader }

ChatRole roleFromString(String? value) {
  switch (value) {
    case 'owner':
      return ChatRole.owner;
    case 'admin':
      return ChatRole.admin;
    case 'reader':
      return ChatRole.reader;
    default:
      return ChatRole.member;
  }
}

String roleToArabic(ChatRole role) {
  switch (role) {
    case ChatRole.owner:
      return 'مالك';
    case ChatRole.admin:
      return 'أدمن';
    case ChatRole.member:
      return 'عضو';
    case ChatRole.reader:
      return 'قارئ';
  }
}

enum ChatType { direct, group }

class ChatMemberInfo {
  const ChatMemberInfo({
    required this.userId,
    required this.role,
    required this.username,
    required this.displayName,
    this.lastReadSeq = 0,
    this.avatarUrl,
  });

  final String userId;
  final ChatRole role;
  final String username;
  final String displayName;

  /// صورة البروفايل من `profiles_public.avatar_url` (بترجع في members
  /// جوه chat_list). فاضية لو المستخدم لسه ماحطّش صورة.
  final String? avatarUrl;

  /// آخر رسالة العضو ده قرأها — منها بنعرف علامة "تمت القراءة".
  final int lastReadSeq;

  factory ChatMemberInfo.fromMap(Map<String, dynamic> map) => ChatMemberInfo(
        userId: map['user_id'] as String,
        role: roleFromString(map['role'] as String?),
        username: (map['username'] as String?) ?? '',
        displayName: (map['display_name'] as String?) ?? '',
        lastReadSeq: (map['last_read_seq'] as num?)?.toInt() ?? 0,
        avatarUrl: (map['avatar_url'] as String?)?.trim().isEmpty ?? true
            ? null
            : (map['avatar_url'] as String).trim(),
      );
}

/// صف من الـ view chat_list.
/// الاسم اللي بيظهر مكان أي حساب اتحذف.
const String deletedAccountLabel = 'حساب محذوف';

class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.type,
    required this.title,
    required this.members,
    required this.myRole,
    required this.seq,
    this.lastMessageText = '',
    this.lastMessageAt,
    this.lastSenderId,
    this.myLastReadSeq = 0,
    this.unreadCount = 0,
    this.photoUrl,
  });

  final String id;
  final ChatType type;
  final String title;
  final List<ChatMemberInfo> members;
  final ChatRole myRole;
  final int seq;
  final String lastMessageText;
  final DateTime? lastMessageAt;
  final String? lastSenderId;

  /// آخر رسالة أنا قرأتها في المحادثة دي.
  final int myLastReadSeq;

  /// عدد غير المقروء — جاي محسوب من السيرفر (seq المحادثة ناقص آخر قراءة).
  final int unreadCount;

  /// مسار صورة المجموعة جوه الباكت (مش لينك) — بيتحوّل للينك موقّع عند العرض.
  final String? photoUrl;

  bool get isGroup => type == ChatType.group;

  bool get canWrite => myRole != ChatRole.reader;
  bool get isAdmin => myRole == ChatRole.owner || myRole == ChatRole.admin;

  List<String> get memberIds => members.map((m) => m.userId).toList();

  ChatMemberInfo? memberById(String uid) {
    for (final m in members) {
      if (m.userId == uid) return m;
    }
    return null;
  }

  /// اسم العضو، ولو مش موجود نرجّع uid.
  /// اسم عضو. الحساب المحذوف مالوش بروفايل أصلاً (sender_id بقى null)،
  /// فبدل ما نعرض uuid أو نقع، بنقول "حساب محذوف".
  /// صورة العضو (للأفاتار في الهيدر والقايمة).
  String? avatarUrlOf(String uid) {
    for (final m in members) {
      if (m.userId == uid) {
        final url = m.avatarUrl?.trim();
        return (url == null || url.isEmpty) ? null : url;
      }
    }
    return null;
  }

  String nameOf(String uid) {
    if (uid.isEmpty) return deletedAccountLabel;
    final m = memberById(uid);
    if (m == null) return deletedAccountLabel;
    final name = m.displayName.isNotEmpty ? m.displayName : m.username;
    return name.isEmpty ? deletedAccountLabel : name;
  }

  /// عنوان المحادثة من وجهة نظر المستخدم الحالي.
  String titleFor(String myUid) {
    if (type == ChatType.group) {
      return title.isEmpty ? 'مجموعة' : title;
    }
    for (final m in members) {
      if (m.userId != myUid) {
        final name = m.displayName.isNotEmpty ? m.displayName : m.username;
        return name.isEmpty ? deletedAccountLabel : name;
      }
    }
    // محادثة فردية من غير الطرف التاني = حسابه اتحذف
    return title.isEmpty ? deletedAccountLabel : title;
  }

  factory ChatSummary.fromMap(Map<String, dynamic> map) {
    final rawMembers = map['members'];
    final members = <ChatMemberInfo>[];
    if (rawMembers is List) {
      for (final item in rawMembers) {
        if (item is Map) {
          members.add(ChatMemberInfo.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }
    final lastAt = map['last_message_at'];
    return ChatSummary(
      id: map['id'] as String,
      type: (map['type'] as String?) == 'group' ? ChatType.group : ChatType.direct,
      title: (map['title'] as String?) ?? '',
      members: members,
      myRole: roleFromString(map['my_role'] as String?),
      seq: (map['seq'] as num?)?.toInt() ?? 0,
      lastMessageText: (map['last_message_text'] as String?) ?? '',
      lastMessageAt: lastAt is String ? DateTime.tryParse(lastAt)?.toLocal() : null,
      myLastReadSeq: (map['my_last_read_seq'] as num?)?.toInt() ?? 0,
      unreadCount: (map['unread_count'] as num?)?.toInt() ?? 0,
      photoUrl: map['photo_url'] as String?,
      lastSenderId: map['last_sender_id'] as String?,
    );
  }
}


/// حالة الكتم والتثبيت لمحادثة، من my_chat_flags().
class ChatFlags {
  const ChatFlags({
    this.mutedUntil,
    this.pinnedAt,
    this.wallpaper,
    this.archivedAt,
  });

  final DateTime? mutedUntil;
  final DateTime? pinnedAt;

  /// وقت الأرشفة (chat_members.archived_at). null = مش مؤرشفة.
  final DateTime? archivedAt;

  bool get archived => archivedAt != null;

  /// خلفية المحادثة زي ما جاية من السيرفر (null = الافتراضي).
  final Map<String, dynamic>? wallpaper;

  bool get muted {
    final until = mutedUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  bool get pinned => pinnedAt != null;

  factory ChatFlags.fromMap(Map<String, dynamic> map) => ChatFlags(
        archivedAt: map['archived_at'] is String
            ? DateTime.tryParse(map['archived_at'] as String)?.toLocal()
            : null,
        mutedUntil: map['muted_until'] is String
            ? DateTime.tryParse(map['muted_until'] as String)?.toLocal()
            : null,
        pinnedAt: map['pinned_at'] is String
            ? DateTime.tryParse(map['pinned_at'] as String)?.toLocal()
            : null,
        wallpaper: map['wallpaper'] is Map
            ? Map<String, dynamic>.from(map['wallpaper'] as Map)
            : null,
      );
}
